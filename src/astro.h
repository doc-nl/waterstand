// Zon en maan: op- en ondergang en maanfase (zonder hardware, ook op een pc te testen).
// Benaderingen met een nauwkeurigheid van ongeveer een minuut (zon) tot een paar
// minuten (maan); ruim genoeg voor een weergave in hele minuten.
#pragma once

#include <time.h>

namespace astro {

// Op- en ondergang op de lokale kalenderdag van `day` (volgens de tijdzone van het
// systeem). Een tijd is 0 als het hemellichaam die dag niet opkomt of ondergaat.
struct RiseSet {
  time_t rise = 0;
  time_t set = 0;
};
RiseSet sun(time_t day, double lat, double lon);
RiseSet moon(time_t day, double lat, double lon);
// Schemering: van eerste licht (rise) tot donker (set), het moment dat de zon `depth`
// graden onder de horizon staat: 6 = burgerlijke, 12 = nautische schemering.
RiseSet twilight(time_t day, double lat, double lon, double depth);

// Naam van de maanfase, bijvoorbeeld "Laatste kwartier" (fase 0-1, zie waterdata::moonPhase).
const char *phaseName(double phase);

}  // namespace astro
