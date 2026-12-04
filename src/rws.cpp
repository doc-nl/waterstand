#include "rws.h"

#include "rws_parse.h"

#include <ArduinoJson.h>
#include <HTTPClient.h>
#include <WiFiClientSecure.h>

namespace rws {

namespace {

const char *URL =
    "https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen";

// Telt de gelezen bytes, voor de seriële log. Geen Stream-subklasse, dus
// ArduinoJson gebruikt deze read() en readBytes() rechtstreeks.
struct CountingStream {
  Stream &s;
  size_t count = 0;
  explicit CountingStream(Stream &stream) : s(stream) {}
  // Stream::read() wacht niet op data; readBytes wacht tot de time-out.
  int read() {
    char c;
    if (s.readBytes(&c, 1) != 1) return -1;
    ++count;
    return (uint8_t)c;
  }
  size_t readBytes(char *buf, size_t len) {
    size_t n = s.readBytes(buf, len);
    count += n;
    return n;
  }
};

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
  // Openbare data zonder inloggegevens; certificaatcontrole staat uit om te
  // voorkomen dat de firmware stopt als Rijkswaterstaat van certificaat wisselt.
  client.setInsecure();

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

  // Direct uit de verbinding lezen in plaats van eerst het hele antwoord in een
  // String te zetten: bij sommige meetpunten (bijvoorbeeld Delfzijl) is de
  // verwachting groter dan 64 kB en werd het antwoord afgekapt.
  // HTTP/1.0 (zie useHTTP10) zorgt dat er geen chunked encoding in de stroom zit.
  CountingStream in(http.getStream());
  JsonDocument doc;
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
