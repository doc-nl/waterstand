#include "rws.h"

#include "rws_ca.h"
#include "rws_parse.h"
#include "config.h"  // secrets.h: RWS_TLS_ONGECONTROLEERD

#include <ArduinoJson.h>
#include <HTTPClient.h>
#include <WiFiClientSecure.h>
#include <esp_heap_caps.h>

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

bool fetchSeries(const char *code, waterdata::Series series, time_t from, time_t to,
                 waterdata::Data &out, String &error) {
  char begin[40], end[40];
  waterdata::formatIsoTime(from, begin, sizeof(begin));
  waterdata::formatIsoTime(to, end, sizeof(end));

  JsonDocument req;
  req["Locatie"]["Code"] = code;
  JsonObject aquo = req["AquoPlusWaarnemingMetadata"]["AquoMetadata"].to<JsonObject>();
  aquo["Compartiment"]["Code"] = "OW";
  aquo["Grootheid"]["Code"] = "WATHTE";
  aquo["Hoedanigheid"]["Code"] = "NAP";
  aquo["ProcesType"] = PROCES_TYPE[series];
  req["Periode"]["Begindatumtijd"] = begin;
  req["Periode"]["Einddatumtijd"] = end;
  String body;
  serializeJson(req, body);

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
    error = "Kan geen verbinding maken";
    return false;
  }
  http.addHeader("Content-Type", "application/json");
  int status = http.POST(body);
  if (status == 204) {  // geen gegevens in deze periode (bijvoorbeeld geen verwachting)
    http.end();
    Serial.printf("[rws] %s: geen gegevens\n", PROCES_TYPE[series]);
    return true;
  }
  if (status < 0) {
    // Geen HTTP-antwoord: geen verbinding, of de TLS-controle (certificaat) faalde.
    char tls[100] = "";
    int tlsCode = client.lastError(tls, sizeof(tls));
    Serial.printf("[rws] %s: %s, TLS %d %s\n", PROCES_TYPE[series], HTTPClient::errorToString(status).c_str(),
                  tlsCode, tls);
    error = String(PROCES_TYPE[series]) + (tlsCode != 0 ? ": certificaat of TLS-fout" : ": geen verbinding");
    http.end();
    return false;
  }
  if (status != 200) {
    error = String(PROCES_TYPE[series]) + ": HTTP " + String(status);
    if (status > 0) {
      String msg = http.getString();
      Serial.printf("[rws] %s\n", msg.c_str());
    }
    http.end();
    return false;
  }

  // Alleen de velden bewaren die we nodig hebben; dat scheelt veel geheugen.
  JsonDocument filter(&psram);
  buildFilter(filter);

  // Direct uit de verbinding lezen in plaats van eerst het hele antwoord in een
  // String te zetten: bij sommige meetpunten (bijvoorbeeld Delfzijl) is de
  // verwachting groter dan 64 kB en werd het antwoord afgekapt.
  // HTTP/1.0 (zie useHTTP10) zorgt dat er geen chunked encoding in de stroom zit.
  Serial.printf("[rws] %s: HTTP %d, lengte %d\n", PROCES_TYPE[series], status, http.getSize());
  Serial.printf("[rws] vrij intern %u, grootste blok %u\n", (unsigned)heap_caps_get_free_size(MALLOC_CAP_INTERNAL),
                (unsigned)heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL));
  ClientReader in(*http.getStreamPtr());
  JsonDocument doc(&psram);
  DeserializationError err = deserializeJson(doc, in, DeserializationOption::Filter(filter));
  http.end();
  if (err) {
    error = String(PROCES_TYPE[series]) + ": JSON " + err.c_str();
    Serial.printf("[rws] %s: %u bytes gelezen, fout %s\n", PROCES_TYPE[series], (unsigned)in.count,
                  err.c_str());
    return false;
  }

  int count = storeMeasurements(doc, series, out);
  Serial.printf("[rws] %s: %d waarden\n", PROCES_TYPE[series], count);
  return true;
}

}  // namespace

bool fetchAll(const char *stationCode, time_t now, waterdata::Data &out, String &error) {
  out.reset(now);
  time_t gridEnd = out.gridStart + (time_t)(waterdata::GRID_SLOTS - 1) * waterdata::SLOT_SECONDS;

  // Veel meetpunten (meren, rivieren, kanalen) hebben alleen een meting; een lege
  // verwachting of astronomisch getij is dan geen fout.
  if (!fetchSeries(stationCode, waterdata::METING, out.gridStart, now, out, error)) return false;
  if (!fetchSeries(stationCode, waterdata::VERWACHTING, out.gridStart, gridEnd, out, error)) return false;
  if (!fetchSeries(stationCode, waterdata::ASTRONOMISCH, out.gridStart, gridEnd, out, error)) return false;

  // Getijstation zonder astronomisch getij: neem dat van een buur binnen 15 km.
  const Station *st = waterdata::findStation(stationCode);
  if (st && (st->flags & ST_GETIJ) && !out.hasSeries(waterdata::ASTRONOMISCH)) {
    if (const Station *buur = waterdata::nearestWith(*st, ST_ASTRONOMISCH, 15)) {
      String ignored;
      if (fetchSeries(buur->code, waterdata::ASTRONOMISCH, out.gridStart, gridEnd, out, ignored) &&
          out.hasSeries(waterdata::ASTRONOMISCH)) {
        out.astroFrom = buur;
        Serial.printf("[rws] astronomisch getij van %s\n", buur->naam);
      }
    }
  }
  out.valid = true;
  return true;
}

}  // namespace rws
