#include "extra.h"

#include <Arduino.h>

#include "extra_parse.h"
#include "rws.h"
#include "temperatuur.h"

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

}  // namespace

void fetch(const char *code, time_t now, waterdata::Extra &out) {
  out = waterdata::Extra();
  out.fetchedAt = now;
  strlcpy(out.forCode, code, sizeof(out.forCode));
  const Station *st = waterdata::findStation(code);

  // Temperatuur: de drie dichtstbijzijnde meetpunten proberen (sommige liggen even stil)
  if (st) {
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
  for (int r = 0; r < waterdata::RIVERS; ++r) {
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
