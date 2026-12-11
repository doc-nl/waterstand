// Watertemperatuur en rivierafvoer van Rijkswaterstaat (alleen Nederland).
#pragma once

#include "waterdata.h"

namespace extra {

// Haalt de watertemperatuur op van het dichtstbijzijnde meetpunt dat die meet (tot
// 40 km van `code`) en de afvoer van de Rijn (Lobith) en de Maas (Megen) met de
// verwachting over 24 uur. Onderdelen die niet lukken ontbreken gewoon.
void fetch(const char *code, time_t now, waterdata::Extra &out);

// Zo vaak opnieuw ophalen (temperatuur en afvoer veranderen langzaam).
constexpr time_t REFRESH_SECONDS = 15 * 60;

}  // namespace extra
