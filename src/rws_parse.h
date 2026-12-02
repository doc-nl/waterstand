// Verwerken van het JSON-antwoord van OphalenWaarnemingen (los van wifi/HTTP,
// zodat het ook op een pc getest kan worden).
#pragma once

#include <ArduinoJson.h>

#include "waterdata.h"

namespace rws {

// Filter zodat ArduinoJson alleen tijdstip en waarde bewaart.
inline void buildFilter(JsonDocument &filter) {
  JsonObject meting = filter["WaarnemingenLijst"][0]["MetingenLijst"][0].to<JsonObject>();
  meting["Tijdstip"] = true;
  meting["Meetwaarde"]["Waarde_Numeriek"] = true;
}

// Zet alle metingen uit het antwoord in het raster. Geeft het aantal geplaatste waarden.
inline int storeMeasurements(const JsonDocument &doc, waterdata::Series series, waterdata::Data &out) {
  int count = 0;
  for (JsonObjectConst w : doc["WaarnemingenLijst"].as<JsonArrayConst>()) {
    for (JsonObjectConst m : w["MetingenLijst"].as<JsonArrayConst>()) {
      time_t t;
      JsonVariantConst v = m["Meetwaarde"]["Waarde_Numeriek"];
      if (v.isNull() || !waterdata::parseIsoTime(m["Tijdstip"] | "", t)) continue;
      if (out.put(series, t, v.as<double>())) ++count;
    }
  }
  return count;
}

}  // namespace rws
