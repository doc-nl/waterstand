#include "extra.h"

#include <Arduino.h>
#include <HTTPClient.h>
#include <WiFiClientSecure.h>

#include "extra_parse.h"
#include "rws.h"
#include "temperatuur.h"
#include "beacondb_ca.h"
#include "wind.h"

namespace extra {

namespace {

constexpr double MAX_TEMP_KM = 40;  // verder weg zegt de temperatuur weinig over jouw water

struct River {
  const char *code;
};
const River RIVER[waterdata::RIVERS] = {{"lobith.bovenrijn.tolkamer"}, {"megen.maas"}};

bool request(const char *code, const char *grootheid, const char *eenheid, const char *procesType, time_t from,
             time_t to, JsonDocument &doc, bool &empty) {
  char begin[40], end[40];
  waterdata::formatIsoTime(from, begin, sizeof(begin));
  waterdata::formatIsoTime(to, end, sizeof(end));
  JsonDocument req;
  req["Locatie"]["Code"] = code;
  JsonObject aquo = req["AquoPlusWaarnemingMetadata"]["AquoMetadata"].to<JsonObject>();
  aquo["Compartiment"]["Code"] = "OW";
  aquo["Grootheid"]["Code"] = grootheid;
  aquo["Eenheid"]["Code"] = eenheid;  // afvoer bestaat ook in m3/d
  if (procesType) aquo["ProcesType"] = procesType;
  req["Periode"]["Begindatumtijd"] = begin;
  req["Periode"]["Einddatumtijd"] = end;
  String body;
  serializeJson(req, body);
  JsonDocument filter(rws::psramAllocator());
  buildFilter(filter);
  String error;
  return rws::post(body, filter, doc, grootheid, error, empty);
}

// Wind bij het meetpunt. De coördinaten gaan afgerond mee (ruim 1 km): meer heeft het weermodel niet nodig.
bool fetchWind(const Station &st, waterdata::Wind &out) {
  WiFiClientSecure client;
  client.setCACert(BEACONDB_ROOT_CA);  // Open-Meteo gebruikt net als beaconDB Let's Encrypt
  HTTPClient http;
  http.setTimeout(15000);
  http.useHTTP10(true);
  http.setUserAgent("waterstand-esp32/1.0");
  char url[320];
  const char *vars = "wind_speed_10m,wind_direction_10m,wind_gusts_10m";
  snprintf(url, sizeof(url),
           "https://api.open-meteo.com/v1/forecast?latitude=%.2f&longitude=%.2f&current=%s&hourly=%s"
           "&wind_speed_unit=ms&timeformat=unixtime&forecast_hours=14",
           st.lat, st.lon, vars, vars);
  if (!http.begin(client, url)) return false;
  int status = http.GET();
  if (status != 200) {
    char tls[100] = "";
    int tlsCode = status < 0 ? client.lastError(tls, sizeof(tls)) : 0;
    Serial.printf("[wind] status %d, TLS %d %s\n", status, tlsCode, tls);
    http.end();
    return false;
  }
  JsonDocument doc(rws::psramAllocator());
  DeserializationError err = deserializeJson(doc, http.getString());
  http.end();
  if (err || !wind::parse(doc, out)) {
    Serial.printf("[wind] antwoord niet te lezen (%s)\n", err.c_str());
    return false;
  }
  Serial.printf("[wind] %.1f m/s uit %.0f graden\n", out.now.speed, out.now.from);
  return true;
}

}  // namespace

void fetch(const char *code, time_t now, uint8_t parts, waterdata::Extra &out) {
  out = waterdata::Extra();
  out.fetchedAt = now;
  strlcpy(out.forCode, code, sizeof(out.forCode));
  const Station *st = waterdata::findStation(code);

  if (st && (parts & waterdata::EXTRA_WIND)) fetchWind(*st, out.wind);

  // Temperatuur: de drie dichtstbijzijnde meetpunten proberen (sommige liggen even stil)
  if (st && (parts & waterdata::EXTRA_TEMP)) {
    int tried[3] = {-1, -1, -1};
    for (int k = 0; k < 3; ++k) {
      int best = -1;
      double bestKm = MAX_TEMP_KM;
      for (int i = 0; i < AANTAL_TEMP_STATIONS; ++i) {
        if (i == tried[0] || i == tried[1]) continue;
        Station p{TEMP_STATIONS[i].code, TEMP_STATIONS[i].naam, TEMP_STATIONS[i].lat, TEMP_STATIONS[i].lon, 0};
        double km = waterdata::distanceKm(st->lat, st->lon, p);
        if (km <= bestKm) {
          bestKm = km;
          best = i;
        }
      }
      if (best < 0) break;
      tried[k] = best;
      JsonDocument doc(rws::psramAllocator());
      bool empty = false;
      if (!request(TEMP_STATIONS[best].code, "T", "oC", "meting", now - 3 * 3600, now, doc, empty) || empty)
        continue;
      Point p = latestShallowest(doc);
      if (!p.valid) continue;
      out.hasTemp = true;
      out.temp = p.value;
      out.tempTime = p.time;
      out.tempName = TEMP_STATIONS[best].naam;
      out.tempKm = (float)bestKm;
      Serial.printf("[extra] temperatuur %.1f bij %s (%.0f km)\n", p.value, out.tempName, bestKm);
      break;
    }
  }

  // Afvoer: meting en verwachting in één verzoek (zonder ProcesType)
  for (int r = 0; r < waterdata::RIVERS && (parts & waterdata::EXTRA_FLOW); ++r) {
    JsonDocument doc(rws::psramAllocator());
    bool empty = false;
    if (!request(RIVER[r].code, "Q", "m3/s", nullptr, now - 6 * 3600, now + 25 * 3600, doc, empty) || empty)
      continue;
    Point p = latestShallowest(doc);
    if (!p.valid || now - p.time > 6 * 3600) continue;
    out.hasFlow[r] = true;
    out.flow[r] = p.value;
    out.flow24[r] = forecastAt(doc, now + 24 * 3600);
    Serial.printf("[extra] afvoer %s %.0f m3/s, over 24 uur %.0f\n", RIVER[r].code, p.value, out.flow24[r]);
  }
  out.valid = true;
}

}  // namespace extra
