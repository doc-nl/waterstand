// Verwerken van het JSON-antwoord van OphalenWaarnemingen (los van wifi/HTTP,
// zodat het ook op een pc getest kan worden).
#pragma once

#include <ArduinoJson.h>
#include <string.h>

#include "getij.h"
#include "waterdata.h"

namespace rws {

// Reeksnummer voor een verzoek zonder ProcesType: Rijkswaterstaat geeft dan meting,
// verwachting en astronomisch getij in één antwoord, elk in een eigen blok.
constexpr int ALL_SERIES = -1;

// Filter zodat ArduinoJson alleen tijdstip, waarde en de soort reeks bewaart.
inline void buildFilter(JsonDocument &filter) {
  JsonObject w = filter["WaarnemingenLijst"][0].to<JsonObject>();
  w["AquoMetadata"]["ProcesType"] = true;
  JsonObject meting = w["MetingenLijst"][0].to<JsonObject>();
  meting["Tijdstip"] = true;
  meting["Meetwaarde"]["Waarde_Numeriek"] = true;
}

// Reeks bij een ProcesType ("meting", "verwachting", "astronomisch"), of -1.
inline int seriesOf(const char *procesType) {
  if (!procesType) return -1;
  if (strcmp(procesType, "meting") == 0) return waterdata::METING;
  if (strcmp(procesType, "verwachting") == 0) return waterdata::VERWACHTING;
  if (strcmp(procesType, "astronomisch") == 0) return waterdata::ASTRONOMISCH;
  return -1;
}

// Zet alle metingen uit het antwoord in het raster. Geeft het aantal geplaatste waarden.
// Met ALL_SERIES bepaalt het ProcesType van elk blok in welke reeks de waarden komen.
inline int storeMeasurements(const JsonDocument &doc, int series, waterdata::Data &out) {
  int count = 0;
  for (JsonObjectConst w : doc["WaarnemingenLijst"].as<JsonArrayConst>()) {
    int s = series == ALL_SERIES ? seriesOf(w["AquoMetadata"]["ProcesType"] | "") : series;
    if (s < 0) continue;
    for (JsonObjectConst m : w["MetingenLijst"].as<JsonArrayConst>()) {
      time_t t;
      JsonVariantConst v = m["Meetwaarde"]["Waarde_Numeriek"];
      if (v.isNull() || !waterdata::parseIsoTime(m["Tijdstip"] | "", t)) continue;
      if (out.put((waterdata::Series)s, t, v.as<double>())) ++count;
    }
  }
  return count;
}

// Berekende hoog- en laagwaters uit het antwoord op een verzoek met groepering GETETBRKD2.
inline void storeExtremes(const JsonDocument &doc, getij::Period &out) {
  for (JsonObjectConst w : doc["WaarnemingenLijst"].as<JsonArrayConst>())
    for (JsonObjectConst m : w["MetingenLijst"].as<JsonArrayConst>()) {
      time_t t;
      JsonVariantConst v = m["Meetwaarde"]["Waarde_Numeriek"];
      if (v.isNull() || !waterdata::parseIsoTime(m["Tijdstip"] | "", t)) continue;
      out.add(t, v.as<double>());
    }
}

}  // namespace rws
