#include "rws.h"

#include "rws_parse.h"

#include <ArduinoJson.h>
#include <HTTPClient.h>
#include <WiFiClientSecure.h>
#include <esp_heap_caps.h>

namespace rws {

namespace {

const char *URL =
    "https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen";

const char *PROCES_TYPE[waterdata::SERIES_COUNT] = {"meting", "verwachting", "astronomisch"};

// Buffer voor het hele antwoord (de verwachting is zo'n 55 kB). Groeit in
// stappen, bij voorkeur in PSRAM. Een String verdubbelt bij het groeien en
// heeft dan een groot aaneengesloten blok nodig; op de ESP32-C5 mislukte dat
// en bleef het antwoord steken op 32 kB.
class Buffer : public Stream {
 public:
  ~Buffer() { free(data_); }
  size_t write(uint8_t b) override { return write(&b, 1); }
  size_t write(const uint8_t *src, size_t n) override {
    if (len_ + n + 1 > cap_ && !grow(len_ + n + 1)) {
      failed_ = true;
      return 0;
    }
    memcpy(data_ + len_, src, n);
    len_ += n;
    data_[len_] = 0;
    return n;
  }
  int available() override { return 0; }
  int read() override { return -1; }
  int peek() override { return -1; }
  void flush() override {}
  const char *data() const { return data_ ? data_ : ""; }
  size_t length() const { return len_; }
  bool failed() const { return failed_; }

 private:
  bool grow(size_t need) {
    size_t cap = cap_ ? cap_ : 16 * 1024;
    while (cap < need) cap += 16 * 1024;
    void *p = heap_caps_realloc(data_, cap, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!p) p = heap_caps_realloc(data_, cap, MALLOC_CAP_8BIT);
    if (!p) return false;
    data_ = (char *)p;
    cap_ = cap;
    return true;
  }
  char *data_ = nullptr;
  size_t len_ = 0, cap_ = 0;
  bool failed_ = false;
};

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
  // Openbare data zonder inloggegevens; certificaatcontrole staat uit om te
  // voorkomen dat de firmware stopt als Rijkswaterstaat van certificaat wisselt.
  client.setInsecure();

  HTTPClient http;
  http.setTimeout(20000);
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
  JsonDocument filter;
  buildFilter(filter);

  // Eerst het hele antwoord binnenhalen (writeToStream handelt chunked encoding af).
  Buffer payload;
  http.writeToStream(&payload);
  http.end();
  if (payload.failed()) {
    error = String(PROCES_TYPE[series]) + ": te weinig geheugen";
    Serial.printf("[rws] geheugen vol na %u bytes (vrij %u, grootste blok %u)\n", payload.length(),
                  heap_caps_get_free_size(MALLOC_CAP_8BIT), heap_caps_get_largest_free_block(MALLOC_CAP_8BIT));
    return false;
  }
  if (payload.length() == 0) {
    error = String(PROCES_TYPE[series]) + ": leeg antwoord";
    return false;
  }

  JsonDocument doc;
  DeserializationError err =
      deserializeJson(doc, payload.data(), payload.length(), DeserializationOption::Filter(filter));
  if (err) {
    error = String(PROCES_TYPE[series]) + ": JSON " + err.c_str();
    Serial.printf("[rws] %u bytes, begin: %.120s\n", payload.length(), payload.data());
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
