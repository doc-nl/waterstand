// Een plaats op naam zoeken in de ingebouwde lijst (include/plaatsenlijst.h, GeoNames) en in de
// namen van de meetpunten. Zonder hardware en zonder internet.
#pragma once

namespace plaatsen {

struct Match {
  const char *name;
  const char *right;  // provincie, of "meetpunt"
  float lat;
  float lon;
};

// Zoekt `query` (hoofdletters, accenten, spaties en leestekens maken niet uit) en geeft het
// aantal gevonden plaatsen, hooguit `max`: eerst namen die zo beginnen, dan namen met een
// woord dat zo begint, dan meetpunten. Binnen een groep de grootste plaats eerst.
int search(const char *query, Match *out, int max);

// Naam van de dichtstbijzijnde plaats, om een plek met alleen coördinaten te benoemen.
const char *nearestName(double lat, double lon);

}  // namespace plaatsen
