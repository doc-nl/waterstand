#include "waterdata.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

namespace waterdata {

namespace {

// Dagen sinds 1970-01-01 voor een gregoriaanse datum (algoritme van H. Hinnant).
int64_t daysFromCivil(int y, unsigned m, unsigned d) {
  y -= m <= 2;
  const int64_t era = (y >= 0 ? y : y - 399) / 400;
  const unsigned yoe = static_cast<unsigned>(y - era * 400);
  const unsigned doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
  const unsigned doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
  return era * 146097 + static_cast<int64_t>(doe) - 719468;
}

bool readInt(const char *&p, int digits, int &out) {
  out = 0;
  for (int i = 0; i < digits; ++i) {
    if (*p < '0' || *p > '9') return false;
    out = out * 10 + (*p++ - '0');
  }
  return true;
}

bool expect(const char *&p, char c) {
  if (*p != c) return false;
  ++p;
  return true;
}

}  // namespace

void Data::reset(time_t now) {
  gridStart = (now / SLOT_SECONDS) * SLOT_SECONDS - (time_t)NOW_SLOT * SLOT_SECONDS;
  for (int s = 0; s < SERIES_COUNT; ++s)
    for (int i = 0; i < GRID_SLOTS; ++i) values[s][i] = NO_VALUE;
  lastMeasurementTime = 0;
  lastMeasurement = NO_VALUE;
  valid = false;
}

bool Data::put(Series s, time_t t, double value) {
  // Rijkswaterstaat gebruikt grote getallen (bijv. 999999999) voor ontbrekende waarden.
  if (isnan(value) || value > 5000 || value < -5000) return false;
  time_t offset = t - gridStart;
  if (offset < 0) return false;
  long slot = (long)((offset + SLOT_SECONDS / 2) / SLOT_SECONDS);
  if (slot >= GRID_SLOTS) return false;
  int16_t v = (int16_t)lround(value);
  values[s][slot] = v;
  if (s == METING && t >= lastMeasurementTime) {
    lastMeasurementTime = t;
    lastMeasurement = v;
  }
  return true;
}

bool parseIsoTime(const char *text, time_t &out) {
  if (!text) return false;
  const char *p = text;
  int y, mo, d, h, mi, s;
  if (!readInt(p, 4, y) || !expect(p, '-') || !readInt(p, 2, mo) || !expect(p, '-') ||
      !readInt(p, 2, d) || !expect(p, 'T') || !readInt(p, 2, h) || !expect(p, ':') ||
      !readInt(p, 2, mi) || !expect(p, ':') || !readInt(p, 2, s))
    return false;
  if (*p == '.') {  // fractie van seconden overslaan
    ++p;
    while (*p >= '0' && *p <= '9') ++p;
  }
  int offsetSec = 0;
  if (*p == 'Z') {
    ++p;
  } else if (*p == '+' || *p == '-') {
    int sign = *p == '-' ? -1 : 1;
    ++p;
    int oh, om;
    if (!readInt(p, 2, oh)) return false;
    if (*p == ':') ++p;
    if (!readInt(p, 2, om)) return false;
    offsetSec = sign * (oh * 3600 + om * 60);
  } else {
    return false;
  }
  if (mo < 1 || mo > 12 || d < 1 || d > 31 || h > 23 || mi > 59 || s > 60) return false;
  int64_t days = daysFromCivil(y, mo, d);
  out = (time_t)(days * 86400 + h * 3600 + mi * 60 + s - offsetSec);
  return true;
}

void formatIsoTime(time_t t, char *buf, int len) {
  struct tm tmv;
  gmtime_r(&t, &tmv);
  snprintf(buf, len, "%04d-%02d-%02dT%02d:%02d:%02d.000+00:00", tmv.tm_year + 1900, tmv.tm_mon + 1,
           tmv.tm_mday, tmv.tm_hour, tmv.tm_min, tmv.tm_sec);
}

const Station *nearestStation(double lat, double lon, double *distanceKm) {
  const double R = 6371.0;
  const double toRad = M_PI / 180.0;
  const Station *best = nullptr;
  double bestDist = 1e12;
  for (int i = 0; i < AANTAL_STATIONS; ++i) {
    const Station &st = STATIONS[i];
    double dLat = (st.lat - lat) * toRad;
    double dLon = (st.lon - lon) * toRad;
    double a = sin(dLat / 2) * sin(dLat / 2) +
               cos(lat * toRad) * cos(st.lat * toRad) * sin(dLon / 2) * sin(dLon / 2);
    double dist = 2 * R * atan2(sqrt(a), sqrt(1 - a));
    if (dist < bestDist) {
      bestDist = dist;
      best = &st;
    }
  }
  if (distanceKm) *distanceKm = bestDist;
  return best;
}

const Station *findStation(const char *code) {
  if (!code || !*code) return nullptr;
  for (int i = 0; i < AANTAL_STATIONS; ++i)
    if (strcmp(STATIONS[i].code, code) == 0) return &STATIONS[i];
  return nullptr;
}

int trend(const Data &d) {
  if (d.lastMeasurement == NO_VALUE) return 0;
  // Vergelijk met de meting van ongeveer 30 minuten eerder.
  long slot = (long)((d.lastMeasurementTime - d.gridStart + SLOT_SECONDS / 2) / SLOT_SECONDS);
  long earlier = slot - 3;
  if (earlier < 0 || slot >= GRID_SLOTS) return 0;
  int16_t prev = d.values[METING][earlier];
  if (prev == NO_VALUE) return 0;
  int diff = d.lastMeasurement - prev;
  if (diff >= 2) return 1;
  if (diff <= -2) return -1;
  return 0;
}

}  // namespace waterdata
