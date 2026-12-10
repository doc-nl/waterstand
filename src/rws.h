// Ophalen van waterstanden bij de Rijkswaterstaat Waterwebservices (DDAPI20).
#pragma once

#include <Arduino.h>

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

}  // namespace rws
