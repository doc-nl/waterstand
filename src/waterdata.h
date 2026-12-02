// Datamodel en hulpfuncties zonder hardware-afhankelijkheden (ook op een pc te testen).
#pragma once

#include <stdint.h>
#include <time.h>

#include "stations.h"

namespace waterdata {

constexpr int SLOT_SECONDS = 600;  // Rijkswaterstaat levert 10-minutenwaarden
constexpr int SLOTS_PER_HOUR = 3600 / SLOT_SECONDS;
constexpr int MAX_HOURS = 12;
constexpr int NOW_SLOT = MAX_HOURS * SLOTS_PER_HOUR;  // index van "nu" in het raster
constexpr int GRID_SLOTS = 2 * NOW_SLOT + 1;           // 12 uur terug t/m 12 uur vooruit
constexpr int16_t NO_VALUE = INT16_MAX;                // gelijk aan LV_CHART_POINT_NONE

enum Series { METING = 0, VERWACHTING = 1, ASTRONOMISCH = 2, SERIES_COUNT = 3 };

// Waarden in cm t.o.v. NAP op een vast raster van 10 minuten rond "nu".
struct Data {
  time_t gridStart = 0;  // tijdstip (UTC epoch) van slot 0
  int16_t values[SERIES_COUNT][GRID_SLOTS];
  time_t lastMeasurementTime = 0;
  int16_t lastMeasurement = NO_VALUE;
  bool valid = false;

  void reset(time_t now);
  // Zet een waarde op het juiste slot. Geeft false als het tijdstip buiten het raster valt.
  bool put(Series s, time_t t, double value);
};

// "2026-12-02T12:40:00.000+01:00" -> UTC epoch. Geeft false bij een ongeldig formaat.
bool parseIsoTime(const char *text, time_t &out);

// UTC epoch -> "2026-12-02T11:40:00.000+00:00" (formaat dat de API accepteert).
void formatIsoTime(time_t t, char *buf, int len);

// Dichtstbijzijnde meetpunt bij een locatie (decimale graden).
const Station *nearestStation(double lat, double lon, double *distanceKm = nullptr);

// Meetpunt op code, of nullptr.
const Station *findStation(const char *code);

// Trend van de meting: +1 stijgend, -1 dalend, 0 gelijk/onbekend.
int trend(const Data &d);

}  // namespace waterdata
