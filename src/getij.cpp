#include "getij.h"

#include <math.h>
#include <string.h>

namespace getij {

time_t midnight(time_t t, int days) {
  struct tm tmv;
  localtime_r(&t, &tmv);
  tmv.tm_mday += days;
  tmv.tm_hour = tmv.tm_min = tmv.tm_sec = 0;
  tmv.tm_isdst = -1;
  return mktime(&tmv);
}

void Period::begin(const char *station, time_t now, int pageNr) {
  valid = failed = false;
  from = nullptr;
  count = 0;
  strncpy(code, station, sizeof(code) - 1);
  code[sizeof(code) - 1] = 0;
  page = pageNr;
  for (int i = 0; i <= TOTAL; ++i) dayStart[i] = midnight(now, pageNr * DAYS - MARGIN + i);
  for (int i = 0; i < TOTAL; ++i) {
    range[i] = -1;
    kind[i] = NONE;
    quarter[i] = -1;
  }
}

void Period::add(time_t t, double cm) {
  if (count >= MAX_EXTREMES || isnan(cm) || fabs(cm) > 30000) return;  // 999999999 = geen waarde
  int i = count++;
  for (; i > 0 && extremes[i - 1].time > t; --i) extremes[i] = extremes[i - 1];  // op tijd houden
  extremes[i] = {t, (int16_t)lround(cm), false};
}

namespace {

// Getijverschil van een dag: voor elk uur het hoogste min het laagste getijextreem binnen een halve
// getijperiode (6 u 10 min) ervoor en erna, gemiddeld over de dag. Zo telt een agger of een dubbele
// hoogwatertop maar een keer. Te weinig uren (rand van de reeks): -1.
float dayRange(const Period &p, time_t start, time_t end) {
  const time_t half = 22200;
  long sum = 0;
  int hours = 0;
  for (time_t t = start + 1800; t < end; t += 3600) {
    int hi = INT16_MIN, lo = INT16_MAX;
    for (int i = 0; i < p.count; ++i) {
      const Extreme &e = p.extremes[i];
      if (e.time < t - half) continue;
      if (e.time > t + half) break;
      if (e.high && e.cm > hi) hi = e.cm;
      if (!e.high && e.cm < lo) lo = e.cm;
    }
    if (hi == INT16_MIN || lo == INT16_MAX) continue;
    sum += hi - lo;
    ++hours;
  }
  return hours >= 16 ? (float)sum / hours : -1;
}

int8_t quarterBetween(time_t from, time_t to) {
  double a = waterdata::moonPhase(from), b = waterdata::moonPhase(to);
  if (b < a) return 0;  // door nul: nieuwe maan
  for (int q = 1; q <= 3; ++q)
    if (a < q * 0.25 && b >= q * 0.25) return q;
  return -1;
}

}  // namespace

void Period::finish() {
  // Rijkswaterstaat zegt niet welke hoog en welke laag is: hoger dan de buren is hoogwater.
  for (int i = 0; i < count; ++i) {
    int sum = 0, n = 0;
    if (i > 0) sum += extremes[i - 1].cm, ++n;
    if (i + 1 < count) sum += extremes[i + 1].cm, ++n;
    extremes[i].high = n && extremes[i].cm > sum / n;
  }
  double total = 0;
  int known = 0;
  for (int d = 0; d < TOTAL; ++d) {
    range[d] = dayRange(*this, dayStart[d], dayStart[d + 1]);
    kind[d] = NONE;
    quarter[d] = quarterBetween(dayStart[d], dayStart[d + 1]);
    if (range[d] >= 0) total += range[d], ++known;
  }
  valid = true;
  if (!known || total / known < 10) return;  // te weinig getij voor springtij en doodtij
  // Springtij: grootste getijverschil vanaf nieuwe of volle maan en de vier dagen erna (bij gelijke
  // waarden de laatste dag). Doodtij: het kleinste vanaf een kwartier (de eerste dag).
  for (int p = 0; p < TOTAL; ++p) {
    if (quarter[p] < 0) continue;
    const bool spring = quarter[p] % 2 == 0;
    int best = -1;
    for (int i = p; i <= p + 4 && i < TOTAL; ++i) {
      if (range[i] < 0) continue;
      if (best >= 0 && (spring ? range[i] < range[best] : range[i] >= range[best])) continue;
      best = i;
    }
    if (best >= 0) kind[best] = spring ? SPRING : NEAP;
  }
}

int Period::dayOf(time_t t) const {
  for (int d = 0; d < TOTAL; ++d)
    if (t >= dayStart[d] && t < dayStart[d + 1]) return d;
  return -1;
}

int Period::next(Kind k, int day) const {
  for (int d = day < 0 ? 0 : day; d < MARGIN + DAYS; ++d)
    if (kind[d] == k) return d;
  return -1;
}

}  // namespace getij
