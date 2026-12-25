#include "waterdata.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

#include "alat.h"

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
  astroFrom = nullptr;
  fullFetchAt = 0;
  code[0] = 0;
}

void Data::rebase(time_t now) {
  time_t newStart = (now / SLOT_SECONDS) * SLOT_SECONDS - (time_t)NOW_SLOT * SLOT_SECONDS;
  long shift = (long)((newStart - gridStart) / SLOT_SECONDS);
  fetchedAt = now;
  if (shift == 0) return;
  // Naar voren schuiven (shift > 0) van laag naar hoog, terug van hoog naar laag, zodat
  // geen waarde wordt overschreven voordat hij verplaatst is.
  for (int s = 0; s < SERIES_COUNT; ++s) {
    for (int k = 0; k < GRID_SLOTS; ++k) {
      int i = shift > 0 ? k : GRID_SLOTS - 1 - k;
      long from = i + shift;
      values[s][i] = from >= 0 && from < GRID_SLOTS ? values[s][from] : NO_VALUE;
    }
  }
  gridStart = newStart;
}

bool Data::fillFrom(const Data &prev) {
  if (!prev.valid || prev.gridStart != gridStart) return false;
  bool filled = false;
  for (int s = 0; s < SERIES_COUNT; ++s) {
    if (hasSeries((Series)s) || !prev.hasSeries((Series)s)) continue;
    memcpy(values[s], prev.values[s], sizeof(values[s]));
    filled = true;
    if (s == METING) {
      lastMeasurement = prev.lastMeasurement;
      lastMeasurementTime = prev.lastMeasurementTime;
    } else if (s == ASTRONOMISCH) {
      astroFrom = prev.astroFrom;
    }
  }
  return filled;
}

bool Data::put(Series s, time_t t, double value) {
  // Rijkswaterstaat gebruikt grote getallen (bijv. 999999999) voor ontbrekende waarden.
  // Epen Geul Cottessen ligt rond +11980 cm NAP; het raster is int16_t.
  if (isnan(value) || value > 30000 || value < -30000) return false;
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

const Station *nearestStation(double lat, double lon, double *distKm, bool includeBare) {
  // Een meetpunt met verwachting of astronomisch getij; met includeBare een kaal
  // meetpunt (alleen meting) als dat minstens 5 km dichterbij ligt.
  const Station *full = nullptr, *any = nullptr;
  double fullDist = 1e12, anyDist = 1e12;
  for (int i = 0; i < AANTAL_STATIONS; ++i) {
    double dist = distanceKm(lat, lon, STATIONS[i]);
    if (dist < anyDist) {
      anyDist = dist;
      any = &STATIONS[i];
    }
    if (STATIONS[i].full() && dist < fullDist) {
      fullDist = dist;
      full = &STATIONS[i];
    }
  }
  bool useFull = full && (!includeBare || fullDist - anyDist < 5);
  if (distKm) *distKm = useFull ? fullDist : anyDist;
  return useFull ? full : any;
}

const Station *nearestWith(const Station &from, uint8_t flag, double maxKm) {
  const Station *best = nullptr;
  double bestDist = maxKm;
  for (int i = 0; i < AANTAL_STATIONS; ++i) {
    if (&STATIONS[i] == &from || !(STATIONS[i].flags & flag)) continue;
    if ((STATIONS[i].flags & ST_MSL) != (from.flags & ST_MSL)) continue;  // geen NAP en MSL door elkaar
    double dist = distanceKm(from.lat, from.lon, STATIONS[i]);
    if (dist <= bestDist) {
      bestDist = dist;
      best = &STATIONS[i];
    }
  }
  return best;
}

bool Data::hasSeries(Series s) const {
  for (int i = 0; i < GRID_SLOTS; ++i)
    if (values[s][i] != NO_VALUE) return true;
  return false;
}

const Station *findStation(const char *code) {
  if (!code || !*code) return nullptr;
  for (int i = 0; i < AANTAL_STATIONS; ++i)
    if (strcmp(STATIONS[i].code, code) == 0) return &STATIONS[i];
  return nullptr;
}

const char *unitFor(const char *code) {
  if (code && strncmp(code, "de.", 3) == 0) return "cm pegel";
  if (code && strncmp(code, "be.", 3) == 0) return "cm TAW";
  const Station *st = findStation(code);
  return st && (st->flags & ST_MSL) ? "cm MSL" : "cm NAP";
}

int napAboveAlat(const char *code) {
  const Station *st = findStation(code);
  if (!st || (st->flags & ST_MSL)) return 0;
  for (const NapBovenAlat &a : NAP_BOVEN_ALAT)
    if (strcmp(a.code, code) == 0) return a.cm;
  return 0;
}

const char *hoedanigheid(const char *code) {
  const Station *st = findStation(code);
  return st && (st->flags & ST_MSL) ? "MSL" : "NAP";
}

namespace {

// Een plateau is een reeks gelijke waarden (rivieren hebben vaak een vlakke
// bodem of top van een half uur of langer). plateauEnd geeft het laatste slot.
int plateauEnd(const int16_t *v, int n, int i) {
  int k = i;
  while (k + 1 < n && v[k + 1] == v[i]) ++k;
  return k;
}

// Extreem op slot i (begin van een plateau): de directe buren voor en na het
// plateau zijn lager (top) of hoger (dal), en binnen `w` slots ligt niets hoger
// (top) of lager (dal). Gelijke plateaus vlak bij elkaar keuren elkaar dus niet
// af; die worden daarna samengevoegd. Een vlak stuk halverwege het dalen of
// stijgen valt af, omdat de buur aan een kant gelijk loopt in dezelfde richting.
// Geeft het middelste slot van het plateau, of -1.
// Zakt (stijgt) het water binnen 6 uur voor en na het plateau i..k minstens
// `drop` cm? Zo telt een lage, vlakke top (Den Helder) toch als hoogwater.
bool prominent(const int16_t *v, int n, int i, int k, bool high, int drop) {
  const int span = 6 * SLOTS_PER_HOUR;
  int left = INT16_MIN, right = INT16_MIN;
  for (int j = i - span < 0 ? 0 : i - span; j < i; ++j)
    if (v[j] != NO_VALUE) { int d = high ? v[i] - v[j] : v[j] - v[i]; if (d > left) left = d; }
  for (int j = k + 1; j <= k + span && j < n; ++j)
    if (v[j] != NO_VALUE) { int d = high ? v[i] - v[j] : v[j] - v[i]; if (d > right) right = d; }
  return left >= drop && right >= drop;
}

int extremeAt(const int16_t *v, int n, int i, int w, bool high, int mid, int drop) {
  if (v[i] == NO_VALUE) return -1;
  if (i > 0 && v[i - 1] == v[i]) return -1;  // niet het begin van het plateau
  int k = plateauEnd(v, n, i);
  if (i < 1 || k >= n - 1) return -1;  // rand van de reeks: onbekend
  auto beyond = [&](int x) { return high ? x < v[i] : x > v[i]; };
  if (v[i - 1] == NO_VALUE || v[k + 1] == NO_VALUE || !beyond(v[i - 1]) || !beyond(v[k + 1])) return -1;
  for (int j = i - w; j <= k + w; ++j) {
    if (j < 0 || j >= n || v[j] == NO_VALUE) continue;
    if (high ? v[j] > v[i] : v[j] < v[i]) return -1;
  }
  // Aan de goede kant van het midden, of duidelijk hoger (lager) dan ervoor en erna.
  if ((high ? v[i] <= mid : v[i] >= mid) && !prominent(v, n, i, k, high, drop)) return -1;
  return (i + k) / 2;
}

}  // namespace

TideInfo shownTides(const Data &d, time_t now) {
  return d.hasSeries(ASTRONOMISCH) ? nextTides(d, now) : TideInfo();
}

TideInfo nextTides(const Data &d, time_t now) {
  TideInfo info;
  // Kies de reeks: verwachting als die genoeg waarden heeft, anders astronomisch.
  const int16_t *v = d.values[VERWACHTING];
  int filled = 0;
  const int window = 24 * SLOTS_PER_HOUR;  // de komende 24 uur
  for (int i = NOW_SLOT; i < NOW_SLOT + window && i < GRID_SLOTS; ++i) filled += v[i] != NO_VALUE;
  info.expected = filled >= window / 2;
  if (!info.expected) v = d.values[ASTRONOMISCH];

  int lo = INT16_MAX, hi = INT16_MIN;
  for (int i = 0; i < GRID_SLOTS; ++i) {
    if (v[i] == NO_VALUE) continue;
    if (v[i] < lo) lo = v[i];
    if (v[i] > hi) hi = v[i];
  }
  if (lo > hi || hi - lo < 10) return info;  // geen bruikbaar getij
  const int mid = (lo + hi) / 2;
  const int drop = (hi - lo) / 4 > 20 ? (hi - lo) / 4 : 20;

  long nowSlot = (long)((now - d.gridStart) / SLOT_SECONDS);
  auto timeOf = [&](int i) { return d.gridStart + (time_t)i * SLOT_SECONDS; };

  // Hoogwaters (ook in het verleden, om laagwaterperiodes af te bakenen)
  int highs[16];
  int nHigh = 0;
  // Hoogwater: hoogste punt binnen 2 uur aan beide kanten.
  for (int i = 0; i < GRID_SLOTS && nHigh < 16; ++i) {
    int x = extremeAt(v, GRID_SLOTS, i, 2 * SLOTS_PER_HOUR, true, mid, drop);
    if (x < 0) continue;
    // Toppen binnen 6,5 uur van elkaar horen bij hetzelfde hoogwater (het getij
    // duurt ongeveer 12,4 uur); houd de hoogste.
    if (nHigh > 0 && x - highs[nHigh - 1] < 13 * SLOTS_PER_HOUR / 2) {
      if (v[x] > v[highs[nHigh - 1]]) highs[nHigh - 1] = x;
      continue;
    }
    highs[nHigh++] = x;
  }

  for (int k = 0; k < nHigh; ++k) {
    if (highs[k] > nowSlot) {
      info.hw = {true, timeOf(highs[k]), v[highs[k]]};
      break;
    }
  }

  // Laagwaterkandidaten, gegroepeerd per periode tussen twee hoogwaters.
  int lows[32];
  int nLow = 0;
  // Laagwaterkandidaat: laagste punt binnen 30 minuten aan beide kanten, zodat
  // ook beide dalen van een agger gevonden worden.
  for (int i = 0; i < GRID_SLOTS && nLow < 32; ++i) {
    int x = extremeAt(v, GRID_SLOTS, i, 3, false, mid, drop);
    if (x < 0) continue;
    // Minima binnen een uur van elkaar zijn hetzelfde laagwater; houd de laagste.
    if (nLow > 0 && x - lows[nLow - 1] < SLOTS_PER_HOUR) {
      if (v[x] < v[lows[nLow - 1]]) lows[nLow - 1] = x;
      continue;
    }
    lows[nLow++] = x;
  }

  auto period = [&](int i) {
    int p = 0;
    while (p < nHigh && highs[p] < i) ++p;
    return p;  // aantal hoogwaters ervoor
  };

  // Is laagwater k maar een rimpel na het echte laagwater? Dan was er in dezelfde periode,
  // hooguit 5 uur eerder, al een minstens zo laag laagwater, met een bult van minder dan
  // 5 cm ertussen (geen agger).
  auto ripple = [&](int k) {
    int i = lows[k];
    for (int m = 0; m < k; ++m) {
      int e = lows[m];
      if (e > nowSlot || i - e > 5 * SLOTS_PER_HOUR || v[e] > v[i] || period(e) != period(i)) continue;
      int bump = v[i];
      for (int j = e; j <= i; ++j)
        if (v[j] != NO_VALUE && v[j] > bump) bump = v[j];
      if (bump - v[i] < 5) return true;
    }
    return false;
  };

  // Zakt het water na laagwater k nog verder, met een bult van minder dan 5 cm ertussen
  // (geen agger)? Dan is k maar een rimpel en geldt het laagste punt erna.
  auto voorbijRimpel = [&](int k) {
    int i = lows[k];
    for (int m = k + 1; m < nLow && period(lows[m]) == period(i); ++m) {
      int bump = v[i];
      for (int j = i; j <= lows[m]; ++j)
        if (v[j] != NO_VALUE && v[j] > bump) bump = v[j];
      if (bump - v[i] >= 5) break;
      if (v[lows[m]] < v[i]) i = lows[m];
    }
    return i;
  };

  for (int k = 0; k < nLow; ++k) {
    if (lows[k] <= nowSlot || ripple(k)) continue;
    int i = voorbijRimpel(k);
    info.lw = {true, timeOf(i), v[i]};
    // Zoek een tweede laagwater in dezelfde periode (agger).
    for (int m = 0; m < nLow; ++m) {
      if (lows[m] == i || period(lows[m]) != period(i)) continue;
      // Een agger: twee laagwaters binnen ongeveer 5 uur, niet twee gewone.
      if (lows[m] - i > 5 * SLOTS_PER_HOUR || i - lows[m] > 5 * SLOTS_PER_HOUR) continue;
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
    if (!info.agger) {
      // Geen agger: het laagwater is het laagste (nog komende) punt van de periode.
      for (int m = k + 1; m < nLow; ++m)
        if (period(lows[m]) == period(i) && v[lows[m]] < info.lw.value)
          info.lw = {true, timeOf(lows[m]), v[lows[m]]};
    }
    break;
  }
  return info;
}

double moonPhase(time_t t) {
  // Fasehoek van de maan met de belangrijkste storingstermen (Meeus, hoofdstuk 48).
  // Nauwkeurig tot op ongeveer een procent; de gemiddelde synodische maand alleen
  // kan er een halve dag naast zitten.
  const double toRad = M_PI / 180.0;
  double T = ((double)t / 86400.0 + 2440587.5 - 2451545.0) / 36525.0;  // eeuwen sinds J2000
  double D = 297.8501921 + 445267.1114034 * T;   // gemiddelde elongatie
  double M = 357.5291092 + 35999.0502909 * T;    // gemiddelde anomalie zon
  double Mp = 134.9633964 + 477198.8675055 * T;  // gemiddelde anomalie maan
  double i = 180.0 - D - 6.289 * sin(Mp * toRad) + 2.100 * sin(M * toRad) -
             1.274 * sin((2 * D - Mp) * toRad) - 0.658 * sin(2 * D * toRad) -
             0.214 * sin(2 * Mp * toRad) - 0.110 * sin(D * toRad);
  double p = fmod((180.0 - i) / 360.0, 1.0);  // elongatie als deel van een omloop
  return p < 0 ? p + 1.0 : p;
}

double moonIllumination(double phase) { return (1.0 - cos(2.0 * M_PI * phase)) / 2.0; }

int springNeap(time_t t) {
  const double synodic = 29.530588853;
  // Dagen sinds de laatste volle of nieuwe maan (halve maand) en sinds het laatste kwartier.
  double half = moonPhase(t) * synodic;
  double sinceSyzygy = fmod(half, synodic / 2);
  double sinceQuarter = fmod(half + synodic / 4, synodic / 2);
  if (sinceSyzygy >= 1.0 && sinceSyzygy <= 4.0) return 1;
  if (sinceQuarter >= 1.0 && sinceQuarter <= 4.0) return -1;
  return 0;
}

Exceedance checkLevel(const Data &d, int level) {
  Exceedance e;
  if (!d.valid) return e;
  if (d.lastMeasurement != NO_VALUE && d.lastMeasurement >= level) {
    e.active = true;
    e.time = d.lastMeasurementTime;
    e.peak = d.lastMeasurement;
  }
  long start = d.lastMeasurement != NO_VALUE
                   ? (long)((d.lastMeasurementTime - d.gridStart + SLOT_SECONDS / 2) / SLOT_SECONDS)
                   : NOW_SLOT;
  if (start < 0) start = 0;
  for (long i = start; i < GRID_SLOTS; ++i) {
    int16_t v = d.values[VERWACHTING][i];
    if (v == NO_VALUE || v < level) continue;
    if (!e.active && !e.expected) e.time = d.gridStart + (time_t)i * SLOT_SECONDS;
    e.expected = true;
    if (v > e.peak) e.peak = v;
  }
  return e;
}

Exceedance checkBelow(const Data &d, int level) {
  Exceedance e;
  if (!d.valid) return e;
  if (d.lastMeasurement != NO_VALUE && d.lastMeasurement <= level) {
    e.active = true;
    e.time = d.lastMeasurementTime;
    e.peak = d.lastMeasurement;
  }
  long start = d.lastMeasurement != NO_VALUE
                   ? (long)((d.lastMeasurementTime - d.gridStart + SLOT_SECONDS / 2) / SLOT_SECONDS)
                   : NOW_SLOT;
  if (start < 0) start = 0;
  for (long i = start; i < GRID_SLOTS; ++i) {
    int16_t v = d.values[VERWACHTING][i];
    if (v == NO_VALUE || v > level) continue;
    if (!e.active && !e.expected) e.time = d.gridStart + (time_t)i * SLOT_SECONDS;
    if (!e.active && !e.expected) e.peak = v;
    e.expected = true;
    if (v < e.peak) e.peak = v;
  }
  return e;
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
