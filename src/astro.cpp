#include "astro.h"

#include <math.h>

namespace astro {

namespace {

constexpr double RAD = M_PI / 180.0;

double days2000(time_t t) { return (double)t / 86400.0 + 2440587.5 - 2451545.0; }

struct Equatorial {
  double ra, dec;  // graden
};

Equatorial fromEcliptic(double lambda, double beta, double d) {
  double eps = (23.439 - 0.0000004 * d) * RAD;
  double l = lambda * RAD, b = beta * RAD;
  double ra = atan2(sin(l) * cos(eps) - tan(b) * sin(eps), cos(l));
  double dec = asin(sin(b) * cos(eps) + cos(b) * sin(eps) * sin(l));
  return {ra / RAD, dec / RAD};
}

// Zon: Astronomical Almanac, lage nauwkeurigheid.
Equatorial sunPos(double d) {
  double g = (357.529 + 0.98560028 * d) * RAD;
  double q = 280.459 + 0.98564736 * d;
  double lambda = q + 1.915 * sin(g) + 0.020 * sin(2 * g);
  return fromEcliptic(lambda, 0, d);
}

// Maan: Astronomical Almanac, lage nauwkeurigheid (ongeveer 0,3 graad).
Equatorial moonPos(double d, double *parallax) {
  double T = d / 36525.0;
  auto s = [](double deg) { return sin(deg * RAD); };
  auto c = [](double deg) { return cos(deg * RAD); };
  double lambda = 218.32 + 481267.881 * T + 6.29 * s(135.0 + 477198.87 * T) -
                  1.27 * s(259.3 - 413335.36 * T) + 0.66 * s(235.7 + 890534.22 * T) +
                  0.21 * s(269.9 + 954397.74 * T) - 0.19 * s(357.5 + 35999.05 * T) -
                  0.11 * s(186.5 + 966404.03 * T);
  double beta = 5.13 * s(93.3 + 483202.02 * T) + 0.28 * s(228.2 + 960400.89 * T) -
                0.28 * s(318.3 + 6003.15 * T) - 0.17 * s(217.6 - 407332.21 * T);
  *parallax = 0.9508 + 0.0518 * c(135.0 + 477198.87 * T) + 0.0095 * c(259.3 - 413335.36 * T) +
              0.0078 * c(235.7 + 890534.22 * T) + 0.0028 * c(269.9 + 954397.74 * T);
  return fromEcliptic(lambda, beta, d);
}

// Hoogte boven de horizon in graden, min de hoogte waarop op- of ondergang valt.
// depth > 0: hoogte van de zon t.o.v. `depth` graden onder de horizon (schemering).
double altitude(bool isMoon, time_t t, double lat, double lon, double depth = 0) {
  double d = days2000(t);
  double h0;
  Equatorial p;
  if (isMoon) {
    double par;
    p = moonPos(d, &par);
    h0 = 0.7275 * par - 0.5667;  // parallax, refractie en halve diameter
  } else {
    p = sunPos(d);
    h0 = depth > 0 ? -depth : -0.833;
  }
  double gmst = 280.46061837 + 360.98564736629 * d;
  double H = (gmst + lon - p.ra) * RAD;
  double alt = asin(sin(lat * RAD) * sin(p.dec * RAD) + cos(lat * RAD) * cos(p.dec * RAD) * cos(H));
  return alt / RAD - h0;
}

RiseSet scan(bool isMoon, time_t day, double lat, double lon, double depth = 0) {
  struct tm tmv;
  localtime_r(&day, &tmv);
  tmv.tm_hour = tmv.tm_min = tmv.tm_sec = 0;
  tmv.tm_isdst = -1;
  time_t start = mktime(&tmv);
  tmv.tm_mday += 1;
  tmv.tm_isdst = -1;
  time_t end = mktime(&tmv);

  RiseSet r;
  const int step = 600;  // 10 minuten, daarna lineair interpoleren
  double prev = altitude(isMoon, start, lat, lon, depth);
  for (time_t t = start + step; t <= end; t += step) {
    double cur = altitude(isMoon, t, lat, lon, depth);
    if ((prev < 0) != (cur < 0)) {
      time_t at = t - step + (time_t)(step * prev / (prev - cur));
      if (prev < 0 && !r.rise) r.rise = at;
      if (prev >= 0 && !r.set) r.set = at;
    }
    prev = cur;
  }
  return r;
}

}  // namespace

RiseSet sun(time_t day, double lat, double lon) { return scan(false, day, lat, lon); }
RiseSet moon(time_t day, double lat, double lon) { return scan(true, day, lat, lon); }
RiseSet twilight(time_t day, double lat, double lon, double depth) { return scan(false, day, lat, lon, depth); }

const char *phaseName(double p) {
  const double day = 1.5 / 29.53;  // anderhalve dag rond de hoofdfasen
  if (p < day || p > 1 - day) return "Nieuwe maan";
  if (fabs(p - 0.25) < day) return "Eerste kwartier";
  if (fabs(p - 0.5) < day) return "Volle maan";
  if (fabs(p - 0.75) < day) return "Laatste kwartier";
  if (p < 0.25) return "Wassende sikkel";
  if (p < 0.5) return "Wassende maan";
  if (p < 0.75) return "Afnemende maan";
  return "Afnemende sikkel";
}

}  // namespace astro
