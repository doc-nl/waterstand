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
  fetchedAt = now;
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

double distanceKm(double lat, double lon, const Station &st) {
  const double R = 6371.0;
  const double toRad = M_PI / 180.0;
  double dLat = (st.lat - lat) * toRad;
  double dLon = (st.lon - lon) * toRad;
  double a = sin(dLat / 2) * sin(dLat / 2) +
             cos(lat * toRad) * cos(st.lat * toRad) * sin(dLon / 2) * sin(dLon / 2);
  return 2 * R * atan2(sqrt(a), sqrt(1 - a));
}

const Station *nearestStation(double lat, double lon, double *distKm) {
  const Station *best = nullptr;
  double bestDist = 1e12;
  for (int i = 0; i < AANTAL_STATIONS; ++i) {
    double dist = distanceKm(lat, lon, STATIONS[i]);
    if (dist < bestDist) {
      bestDist = dist;
      best = &STATIONS[i];
    }
  }
  if (distKm) *distKm = bestDist;
  return best;
}

const Station *findStation(const char *code) {
  if (!code || !*code) return nullptr;
  for (int i = 0; i < AANTAL_STATIONS; ++i)
    if (strcmp(STATIONS[i].code, code) == 0) return &STATIONS[i];
  return nullptr;
}

namespace {

// Hoogwater: hoogste punt binnen 2 uur aan beide kanten en boven het midden van
// het getijbereik. Bij een plateau telt het eerste punt.
bool isHigh(const int16_t *v, int n, int i, int mid) {
  if (v[i] == NO_VALUE || v[i] <= mid) return false;
  const int w = 2 * SLOTS_PER_HOUR;
  for (int j = i - w; j <= i + w; ++j) {
    if (j < 0 || j >= n || j == i || v[j] == NO_VALUE) continue;
    if (j < i ? v[j] >= v[i] : v[j] > v[i]) return false;
  }
  // Niet aan de rand van de reeks, anders weten we niet of het echt een top is.
  return i >= w / 2 && i < n - w / 2;
}

// Laagwater-kandidaat: laagste punt binnen 30 minuten aan beide kanten en onder het midden.
bool isLow(const int16_t *v, int n, int i, int mid) {
  if (v[i] == NO_VALUE || v[i] >= mid) return false;
  const int w = 3;
  if (i < w || i >= n - w) return false;
  for (int j = i - w; j <= i + w; ++j) {
    if (j == i || v[j] == NO_VALUE) continue;
    if (j < i ? v[j] <= v[i] : v[j] < v[i]) return false;
  }
  return true;
}

}  // namespace

TideInfo nextTides(const Data &d, time_t now) {
  TideInfo info;
  // Kies de reeks: verwachting als die genoeg waarden heeft, anders astronomisch.
  const int16_t *v = d.values[VERWACHTING];
  int filled = 0;
  for (int i = NOW_SLOT; i < GRID_SLOTS; ++i) filled += v[i] != NO_VALUE;
  if (filled < (GRID_SLOTS - NOW_SLOT) / 2) v = d.values[ASTRONOMISCH];

  int lo = INT16_MAX, hi = INT16_MIN;
  for (int i = 0; i < GRID_SLOTS; ++i) {
    if (v[i] == NO_VALUE) continue;
    if (v[i] < lo) lo = v[i];
    if (v[i] > hi) hi = v[i];
  }
  if (lo > hi || hi - lo < 10) return info;  // geen bruikbaar getij
  const int mid = (lo + hi) / 2;

  long nowSlot = (long)((now - d.gridStart) / SLOT_SECONDS);
  auto timeOf = [&](int i) { return d.gridStart + (time_t)i * SLOT_SECONDS; };

  // Hoogwaters (ook in het verleden, om laagwaterperiodes af te bakenen)
  int highs[16];
  int nHigh = 0;
  for (int i = 0; i < GRID_SLOTS && nHigh < 16; ++i)
    if (isHigh(v, GRID_SLOTS, i, mid)) highs[nHigh++] = i;

  for (int k = 0; k < nHigh; ++k) {
    if (highs[k] > nowSlot) {
      info.hw = {true, timeOf(highs[k]), v[highs[k]]};
      break;
    }
  }

  // Laagwaterkandidaten, gegroepeerd per periode tussen twee hoogwaters.
  int lows[32];
  int nLow = 0;
  for (int i = 0; i < GRID_SLOTS && nLow < 32; ++i)
    if (isLow(v, GRID_SLOTS, i, mid)) {
      // Minima binnen een uur van elkaar zijn hetzelfde laagwater; houd de laagste.
      if (nLow > 0 && i - lows[nLow - 1] < SLOTS_PER_HOUR) {
        if (v[i] < v[lows[nLow - 1]]) lows[nLow - 1] = i;
        continue;
      }
      lows[nLow++] = i;
    }

  auto period = [&](int i) {
    int p = 0;
    while (p < nHigh && highs[p] < i) ++p;
    return p;  // aantal hoogwaters ervoor
  };

  for (int k = 0; k < nLow; ++k) {
    if (lows[k] <= nowSlot) continue;
    int i = lows[k];
    info.lw = {true, timeOf(i), v[i]};
    // Zoek een tweede laagwater in dezelfde periode (agger).
    for (int m = 0; m < nLow; ++m) {
      if (m == k || period(lows[m]) != period(i)) continue;
      int a = lows[m] < i ? lows[m] : i;
      int b = lows[m] < i ? i : lows[m];
      int bump = INT16_MIN;
      for (int j = a; j <= b; ++j)
        if (v[j] != NO_VALUE && v[j] > bump) bump = v[j];
      int higherLow = v[a] > v[b] ? v[a] : v[b];
      if (bump - higherLow >= 5) {  // duidelijke opleving tussen de twee laagwaters
        info.agger = true;
        info.lw2 = {true, timeOf(lows[m]), v[lows[m]]};
        break;
      }
    }
    break;
  }
  return info;
}

double moonPhase(time_t t) {
  const double synodic = 29.530588853;            // dagen
  const double newMoon2000 = 947182440.0;         // 6 januari 2000 18:14 UTC
  double days = ((double)t - newMoon2000) / 86400.0;
  double p = fmod(days / synodic, 1.0);
  return p < 0 ? p + 1.0 : p;
}

double moonIllumination(double phase) { return (1.0 - cos(2.0 * M_PI * phase)) / 2.0; }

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
