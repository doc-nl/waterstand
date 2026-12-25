// Ophalen van waterstanden bij de Rijkswaterstaat Waterwebservices (DDAPI20).
#pragma once

#include <Arduino.h>
#include <ArduinoJson.h>

#include "getij.h"
#include "waterdata.h"

namespace rws {

// Haalt meting, verwachting en astronomisch getij op voor het hele raster (zie
// waterdata.h: 48 uur terug t/m 48 uur vooruit), in één verzoek. Bij een fout staat
// de reden in `error`.
bool fetchAll(const char *stationCode, time_t now, waterdata::Data &out, String &error);

// Ververst `data`: als die van hetzelfde meetpunt is en de laatste volledige keer
// minder dan drie uur geleden, alleen het nieuwe stuk (ruim driekwart minder data);
// anders alles (fetchAll).
bool refresh(const char *stationCode, time_t now, waterdata::Data &data, String &error);

// Haalt de berekende hoog- en laagwaters (astronomisch getij) op voor een bladzijde van de
// getijkalender, zo'n 50 kB. Heeft het meetpunt ze zelf niet, dan die van een buur binnen 15 km
// (out.from). Zonder getij is out.valid true en out.count 0; bij een fout is out.failed true.
void fetchExtremes(const char *stationCode, time_t now, int page, getij::Period &out);

// Eén POST naar OphalenWaarnemingen van Rijkswaterstaat (met certificaatcontrole). Het
// antwoord wordt met `filter` rechtstreeks uit de verbinding in `doc` gelezen. HTTP 204
// (geen gegevens) is geen fout: dan is `empty` true. `name` staat in meldingen.
bool post(const String &body, const JsonDocument &filter, JsonDocument &doc, const char *name, String &error,
          bool &empty);

// Geheugen voor ArduinoJson in PSRAM, zodat TLS genoeg intern geheugen houdt.
ArduinoJson::Allocator *psramAllocator();

}  // namespace rws
