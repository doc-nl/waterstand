// Ophalen van waterstanden bij de Rijkswaterstaat Waterwebservices (DDAPI20).
#pragma once

#include <Arduino.h>

#include "waterdata.h"

namespace rws {

// Haalt meting, verwachting en astronomisch getij op voor 12 uur terug t/m
// 12 uur vooruit rond `now`. Bij een fout staat de reden in `error`.
bool fetchAll(const char *stationCode, time_t now, waterdata::Data &out, String &error);

}  // namespace rws
