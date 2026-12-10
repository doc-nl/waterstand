// Verwerken van de antwoorden voor watertemperatuur en afvoer (los van wifi/HTTP,
// zodat het ook op een pc te bouwen is).
#pragma once

#include <ArduinoJson.h>
#include <math.h>
#include <string.h>

#include "waterdata.h"

namespace extra {

// Filter: tijdstip, waarde, diepte van de opname en de soort reeks.
inline void buildFilter(JsonDocument &filter) {
  JsonObject w = filter["WaarnemingenLijst"][0].to<JsonObject>();
  w["AquoMetadata"]["ProcesType"] = true;
  JsonObject m = w["MetingenLijst"][0].to<JsonObject>();
  m["Tijdstip"] = true;
  m["Meetwaarde"]["Waarde_Numeriek"] = true;
  m["WaarnemingMetadata"]["Bemonsteringshoogte"] = true;
}

struct Point {
  bool valid = false;
  time_t time = 0;
  float value = 0;
};

// Een reeks mag zoveel ouder zijn dan de nieuwste reeks en toch gekozen worden omdat
// hij minder diep meet.
constexpr time_t MAX_DEPTH_LAG = 3 * 3600;

// Laatste meting uit een antwoord. Levert Rijkswaterstaat meerdere reeksen (bijvoorbeeld
// temperatuur op verschillende diepten, zoals bij Hoek van Holland), dan de minst diepe
// opname, tenzij die meer dan drie uur achterloopt op de nieuwste reeks.
// Alleen blokken met ProcesType "meting" (of zonder ProcesType) tellen mee.
inline Point latestShallowest(const JsonDocument &doc) {
  struct Block {
    Point last;
    double depth;
  } blocks[8];
  int n = 0;
  time_t newest = 0;
  for (JsonObjectConst w : doc["WaarnemingenLijst"].as<JsonArrayConst>()) {
    const char *pt = w["AquoMetadata"]["ProcesType"] | "meting";
    if (strcmp(pt, "meting") != 0 || n >= 8) continue;
    Block b{{}, INFINITY};
    for (JsonObjectConst m : w["MetingenLijst"].as<JsonArrayConst>()) {
      JsonVariantConst h = m["WaarnemingMetadata"]["Bemonsteringshoogte"];
      if (isinf(b.depth) && !h.isNull()) {
        double d = h.is<const char *>() ? atof(h.as<const char *>()) : h.as<double>();
        if (fabs(d) < 9e8) b.depth = fabs(d);
      }
      time_t t;
      JsonVariantConst v = m["Meetwaarde"]["Waarde_Numeriek"];
      if (v.isNull() || !waterdata::parseIsoTime(m["Tijdstip"] | "", t)) continue;
      double val = v.as<double>();
      if (val > 9e8 || val < -9e8) continue;  // 999999999 = geen waarde
      if (!b.last.valid || t >= b.last.time) b.last = {true, t, (float)val};
    }
    if (!b.last.valid) continue;
    if (b.last.time > newest) newest = b.last.time;
    blocks[n++] = b;
  }
  Point best;
  double bestDepth = INFINITY;
  for (int i = 0; i < n; ++i) {
    const Block &b = blocks[i];
    if (newest - b.last.time > MAX_DEPTH_LAG) continue;
    bool better = !best.valid || b.depth < bestDepth || (b.depth == bestDepth && b.last.time > best.time);
    if (better) {
      best = b.last;
      bestDepth = b.depth;
    }
  }
  return best;
}

// Verwachting die het dichtst bij `at` ligt (hooguit drie uur ernaast), of -1.
inline float forecastAt(const JsonDocument &doc, time_t at) {
  float best = -1;
  time_t bestDiff = 3 * 3600 + 1;
  for (JsonObjectConst w : doc["WaarnemingenLijst"].as<JsonArrayConst>()) {
    if (strcmp(w["AquoMetadata"]["ProcesType"] | "", "verwachting") != 0) continue;
    for (JsonObjectConst m : w["MetingenLijst"].as<JsonArrayConst>()) {
      time_t t;
      JsonVariantConst v = m["Meetwaarde"]["Waarde_Numeriek"];
      if (v.isNull() || !waterdata::parseIsoTime(m["Tijdstip"] | "", t)) continue;
      double val = v.as<double>();
      if (val > 9e8 || val < -9e8) continue;
      time_t diff = t > at ? t - at : at - t;
      if (diff < bestDiff) {
        bestDiff = diff;
        best = (float)val;
      }
    }
  }
  return best;
}

}  // namespace extra
