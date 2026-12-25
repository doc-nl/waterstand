// Watertemperatuur en rivierafvoer van Rijkswaterstaat en de wind van Open-Meteo.
#pragma once

#include "waterdata.h"

namespace extra {

// Haalt op wat in `parts` (waterdata::ExtraParts) aanstaat: de wind bij het meetpunt, de watertemperatuur van het dichtstbijzijnde meetpunt dat die meet (tot
// 40 km van `code`) en de afvoer van de Rijn (Lobith) en de Maas (Megen) met de
// verwachting over 24 uur. Onderdelen die niet lukken ontbreken gewoon.
void fetch(const char *code, time_t now, uint8_t parts, waterdata::Extra &out);

// Zo vaak opnieuw ophalen (dit verandert allemaal langzaam).
constexpr time_t REFRESH_SECONDS = 15 * 60;

}  // namespace extra
