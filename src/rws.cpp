#include "rws.h"

#include "rws_ca.h"
#include "rws_parse.h"
#include "taal.h"
#include "config.h"  // secrets.h: RWS_TLS_ONGECONTROLEERD

#include <ArduinoJson.h>
#include <HTTPClient.h>
#include <WiFiClientSecure.h>
#include <esp_heap_caps.h>
#include <mbedtls/ssl.h>
#include <mbedtls/x509.h>

namespace rws {

namespace {

const char *URL =
    "https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen";

// Leest het antwoord rechtstreeks van de verbinding voor ArduinoJson en telt de
// bytes voor de seriële log. Wacht zelf op data (tot 20 s stilte), zodat de
// time-out van Stream er niet toe doet. Geen Stream-subklasse, dus ArduinoJson
// gebruikt deze read() en readBytes() rechtstreeks.
struct ClientReader {
  Client &c;
  size_t count = 0;
  explicit ClientReader(Client &client) : c(client) {}

  // Wacht tot er data is; false als de verbinding dicht is of te lang stil blijft.
  bool waitData() {
    uint32_t start = millis();
    while (c.available() <= 0) {
      if (!c.connected() || millis() - start > 20000) return c.available() > 0;
      delay(2);
    }
    return true;
  }
  int read() {
    uint8_t b;
    return readBytes((char *)&b, 1) == 1 ? b : -1;
  }
  size_t readBytes(char *buf, size_t len) {
    size_t n = 0;
    while (n < len && (n == 0 ? waitData() : c.available() > 0)) {
      int r = c.read((uint8_t *)buf + n, len - n);
      if (r <= 0) break;
      n += r;
    }
    count += n;
    return n;
  }
};

// ArduinoJson in PSRAM: een verwachting van 48 uur zijn honderden kleine stukjes
// geheugen. In intern RAM blijft er dan te weinig over voor de TLS-versleuteling
// ("esp-aes: Failed to allocate memory") en breekt de verbinding halverwege af.
struct PsramAllocator : ArduinoJson::Allocator {
  void *allocate(size_t n) override {
    void *p = heap_caps_malloc(n, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    return p ? p : malloc(n);
  }
  void deallocate(void *p) override { heap_caps_free(p); }
  void *reallocate(void *p, size_t n) override {
    void *q = heap_caps_realloc(p, n, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    return q ? q : realloc(p, n);
  }
} psram;

const char *PROCES_TYPE[waterdata::SERIES_COUNT] = {"meting", "verwachting", "astronomisch"};

const char *seriesName(int series) { return series >= 0 ? PROCES_TYPE[series] : "waterstand"; }

// Haalt een reeks (of met ALL_SERIES alle drie in één antwoord) op over een periode en
// zet de waarden in het raster. Eén verzoek is één TLS-verbinding: dat kost op de ESP32
// het meeste tijd, dus liever één groot antwoord dan drie kleine.
bool fetchPart(const char *code, int series, time_t from, time_t to, waterdata::Data &out, String &error) {
  char begin[40], end[40];
  waterdata::formatIsoTime(from, begin, sizeof(begin));
  waterdata::formatIsoTime(to, end, sizeof(end));
  const char *name = seriesName(series);

  JsonDocument req;
  req["Locatie"]["Code"] = code;
  JsonObject aquo = req["AquoPlusWaarnemingMetadata"]["AquoMetadata"].to<JsonObject>();
  aquo["Compartiment"]["Code"] = "OW";
  aquo["Grootheid"]["Code"] = "WATHTE";
  aquo["Hoedanigheid"]["Code"] = waterdata::hoedanigheid(code);  // NAP, of MSL op zee
  if (series >= 0) aquo["ProcesType"] = name;
  req["Periode"]["Begindatumtijd"] = begin;
  req["Periode"]["Einddatumtijd"] = end;
  String body;
  serializeJson(req, body);

  // Alleen de velden bewaren die we nodig hebben; dat scheelt veel geheugen.
  JsonDocument filter(&psram);
  buildFilter(filter);
  JsonDocument doc(&psram);
  bool empty = false;
  if (!post(body, filter, doc, name, error, empty)) return false;
  if (empty) return true;  // geen gegevens in deze periode (bijvoorbeeld geen verwachting)
  int count = storeMeasurements(doc, series, out);
  Serial.printf("[rws] %s: %d waarden\n", name, count);
  return true;
}

// Getijstation zonder astronomisch getij: neem dat van een buur binnen 15 km.
void astroFromNeighbour(const char *code, waterdata::Data &out) {
  const Station *st = waterdata::findStation(code);
  if (!st || !(st->flags & ST_GETIJ) || out.hasSeries(waterdata::ASTRONOMISCH)) return;
  if (const Station *buur = waterdata::nearestWith(*st, ST_ASTRONOMISCH, 15)) {
    String ignored;
    if (fetchPart(buur->code, waterdata::ASTRONOMISCH, out.gridStart, out.gridEnd(), out, ignored) &&
        out.hasSeries(waterdata::ASTRONOMISCH)) {
      out.astroFrom = buur;
      Serial.printf("[rws] astronomisch getij van %s\n", buur->naam);
    }
  }
}

// Na zoveel tijd wordt weer alles opgehaald in plaats van alleen het nieuwe stuk.
constexpr time_t FULL_REFRESH = 3 * 3600;
// Ontbrak er een reeks die we wel hadden (storing): na zoveel tijd weer alles ophalen.
constexpr time_t RETRY_FULL = 15 * 60;
// Bij verversen: de meting vanaf een uur voor de laatste meting (late of gecorrigeerde
// waarden) en de verwachting vanaf drie uur terug (die wordt bijgesteld).
constexpr time_t MEASUREMENT_OVERLAP = 3600, FORECAST_OVERLAP = 3 * 3600;

}  // namespace

ArduinoJson::Allocator *psramAllocator() { return &psram; }

bool post(const String &body, const JsonDocument &filter, JsonDocument &doc, const char *name, String &error,
          bool &empty) {
  empty = false;
  uint32_t startMs = millis();
  WiFiClientSecure client;
#ifdef RWS_TLS_ONGECONTROLEERD
  // Alleen voor noodgevallen (zie secrets.example.h): versleuteld, maar zonder
  // te controleren of de server echt van Rijkswaterstaat is.
  client.setInsecure();
#else
  // Controleer dat we echt met Rijkswaterstaat praten, zodat niemand op het
  // wifi-netwerk valse waterstanden kan laten zien. De klok staat al goed (NTP),
  // want de geldigheid van het certificaat wordt ook gecontroleerd.
  client.setCACert(RWS_ROOT_CA);
#endif

  HTTPClient http;
  http.setTimeout(20000);
  http.useHTTP10(true);  // geen chunked encoding, zodat het antwoord als stroom te lezen is
  if (!http.begin(client, URL)) {
    error = L("geen verbinding");
    return false;
  }
  Serial.printf("[rws] voor verbinden: intern vrij %u, grootste blok %u\n", (unsigned)heap_caps_get_free_size(MALLOC_CAP_INTERNAL),
                (unsigned)heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL));
  http.addHeader("Content-Type", "application/json");
  int status = http.POST(body);
  if (status == 204) {  // geen gegevens in deze periode (bijvoorbeeld geen verwachting)
    http.end();
    Serial.printf("[rws] %s: geen gegevens\n", name);
    empty = true;
    return true;
  }
  if (status < 0) {
    // Geen HTTP-antwoord: geen verbinding, of de TLS-controle (certificaat) faalde.
    char tls[100] = "";
    int tlsCode = client.lastError(tls, sizeof(tls));
    Serial.printf("[rws] %s: %s, TLS %d %s\n", name, HTTPClient::errorToString(status).c_str(),
                  tlsCode, tls);
    const char *why = tlsCode == MBEDTLS_ERR_X509_CERT_VERIFY_FAILED ? L("certificaat klopt niet")
                      : tlsCode == MBEDTLS_ERR_SSL_ALLOC_FAILED      ? L("te weinig geheugen")
                      : tlsCode != 0                                 ? L("geen beveiligde verbinding")
                                                                     : L("geen verbinding");
    error = String(L(name)) + ": " + why;
    http.end();
    return false;
  }
  if (status != 200) {
    error = String(L(name)) + ": HTTP " + String(status);
    if (status > 0) {
      String msg = http.getString();
      Serial.printf("[rws] %s\n", msg.c_str());
    }
    http.end();
    return false;
  }

  // Direct uit de verbinding lezen in plaats van eerst het hele antwoord in een
  // String te zetten: bij sommige meetpunten (bijvoorbeeld Delfzijl) is de
  // verwachting groter dan 64 kB en werd het antwoord afgekapt.
  // HTTP/1.0 (zie useHTTP10) zorgt dat er geen chunked encoding in de stroom zit.
  Serial.printf("[rws] %s: HTTP %d, lengte %d\n", name, status, http.getSize());
  Serial.printf("[rws] vrij intern %u, grootste blok %u\n", (unsigned)heap_caps_get_free_size(MALLOC_CAP_INTERNAL),
                (unsigned)heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL));
  ClientReader in(*http.getStreamPtr());
  DeserializationError err = deserializeJson(doc, in, DeserializationOption::Filter(filter));
  http.end();
  if (err) {
    error = String(L(name)) + ": JSON " + err.c_str();
    Serial.printf("[rws] %s: %u bytes gelezen, fout %s\n", name, (unsigned)in.count,
                  err.c_str());
    return false;
  }

  Serial.printf("[rws] %s: %u kB in %u ms\n", name, (unsigned)(in.count / 1024), (unsigned)(millis() - startMs));
  return true;
}


bool fetchAll(const char *stationCode, time_t now, waterdata::Data &out, String &error) {
  out.reset(now);
  strlcpy(out.code, stationCode, sizeof(out.code));
  // Veel meetpunten (meren, rivieren, kanalen) hebben alleen een meting; een lege
  // verwachting of astronomisch getij is dan geen fout.
  if (!fetchPart(stationCode, ALL_SERIES, out.gridStart, out.gridEnd(), out, error)) return false;
  astroFromNeighbour(stationCode, out);
  out.fullFetchAt = now;
  out.valid = true;
  return true;
}

void fetchExtremes(const char *stationCode, time_t now, int page, getij::Period &out) {
  out.begin(stationCode, now, page);
  const Station *own = waterdata::findStation(stationCode);
  if (!own) {
    out.valid = true;
    return;
  }
  // Eerst het meetpunt zelf, dan de dichtstbijzijnde buren met astronomisch getij (niet op zee)
  const Station *tried[3] = {};
  int n = 0;
  if (own->flags & ST_ASTRONOMISCH) tried[n++] = own;
  while (n < 3 && (own->flags & ST_GETIJ)) {
    const Station *best = nullptr;
    double bestKm = 15;
    for (const Station &s : STATIONS) {
      if (&s == own || !(s.flags & ST_ASTRONOMISCH) || (s.flags & ST_MSL)) continue;
      bool seen = false;
      for (int i = 0; i < n; ++i) seen |= tried[i] == &s;
      double km = waterdata::distanceKm(own->lat, own->lon, s);
      if (seen || km > bestKm) continue;
      best = &s;
      bestKm = km;
    }
    if (!best) break;
    tried[n++] = best;
  }

  for (int i = 0; i < n; ++i) {
    char begin[40], end[40];
    waterdata::formatIsoTime(out.dayStart[0], begin, sizeof(begin));
    waterdata::formatIsoTime(out.dayStart[getij::TOTAL], end, sizeof(end));
    const bool msl = tried[i]->flags & ST_MSL;
    JsonDocument req;
    req["Locatie"]["Code"] = tried[i]->code;
    JsonObject aquo = req["AquoPlusWaarnemingMetadata"]["AquoMetadata"].to<JsonObject>();
    aquo["Compartiment"]["Code"] = "OW";
    aquo["Grootheid"]["Code"] = "WATHTE";
    aquo["Hoedanigheid"]["Code"] = msl ? "MSL" : "NAP";
    aquo["ProcesType"] = "astronomisch";
    aquo["Groepering"]["Code"] = msl ? "GETETBRKDMSL2" : "GETETBRKD2";
    req["Periode"]["Begindatumtijd"] = begin;
    req["Periode"]["Einddatumtijd"] = end;
    String body, error;
    serializeJson(req, body);
    JsonDocument filter(&psram), doc(&psram);
    buildFilter(filter);
    bool empty = false;
    if (!post(body, filter, doc, "getijkalender", error, empty)) {
      out.failed = true;
      return;
    }
    if (!empty) storeExtremes(doc, out);
    if (out.count >= 4) {
      if (tried[i] != own) out.from = tried[i];
      break;
    }
    out.count = 0;
  }
  out.finish();
  Serial.printf("[getij] %d hoog- en laagwaters%s%s\n", out.count, out.from ? " van " : "", out.from ? out.from->naam : "");
}

bool refresh(const char *stationCode, time_t now, waterdata::Data &data, String &error) {
  bool canUpdate = data.valid && data.fullFetchAt > 0 && now >= data.fullFetchAt &&
                   now - data.fullFetchAt < FULL_REFRESH && strcmp(data.code, stationCode) == 0 &&
                   data.hasSeries(waterdata::METING);
  if (!canUpdate) {
    // Bewaar wat er al was: mislukt het ophalen of ontbreekt er een hele reeks in het
    // antwoord, dan blijft de oude staan in plaats van een lege grafiek.
    static waterdata::Data known;  // te groot voor de stack van de taak
    bool same = data.valid && strcmp(data.code, stationCode) == 0;
    if (same) known = data;
    bool ok = fetchAll(stationCode, now, data, error);
    if (!same) return ok;
    if (!ok) {
      data = known;
      data.fullFetchAt = 0;
      return false;
    }
    known.rebase(now);
    if (data.fillFrom(known)) {
      data.fullFetchAt = now - FULL_REFRESH + RETRY_FULL;
      Serial.println("[rws] reeks ontbreekt in het antwoord: vorige gegevens gehouden");
    }
    return true;
  }

  // Alleen het nieuwe stuk, in één verzoek voor alle reeksen. Het astronomisch getij
  // komt dan ook vanaf dat moment mee; dat is klein en scheelt een tweede verbinding.
  time_t prevEnd = data.gridEnd();
  data.rebase(now);
  time_t from = now - FORECAST_OVERLAP;
  if (data.lastMeasurementTime && data.lastMeasurementTime - MEASUREMENT_OVERLAP < from)
    from = data.lastMeasurementTime - MEASUREMENT_OVERLAP;
  if (from < data.gridStart) from = data.gridStart;
  bool ok = fetchPart(stationCode, ALL_SERIES, from, data.gridEnd(), data, error);
  if (ok && data.astroFrom && prevEnd < data.gridEnd()) {
    String ignored;  // astronomisch getij van een buur: alleen het stuk dat erbij komt
    fetchPart(data.astroFrom->code, waterdata::ASTRONOMISCH, prevEnd, data.gridEnd(), data, ignored);
  }
  if (!ok) data.fullFetchAt = 0;  // volgende keer weer alles
  return ok;
}

}  // namespace rws
