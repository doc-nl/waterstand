// Ophalen van waterstanden bij de Rijkswaterstaat Waterwebservices (DDAPI20).
#pragma once

#include <Arduino.h>

#include "waterdata.h"

namespace rws {

// Haalt meting, verwachting en astronomisch getij op voor het hele raster (zie
// waterdata.h: 24 uur terug t/m 24 uur vooruit). Bij een fout staat de reden in `error`.

bool fetchAll(const char *stationCode, time_t now, waterdata::Data &out, String &error);

}  // namespace rws
