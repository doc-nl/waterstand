#include "plaatsen.h"

#include <math.h>
#include <stddef.h>

#include "plaatsenlijst.h"
#include "stations.h"

namespace plaatsen {

namespace {

// Volgend teken van een UTF-8-tekst als kleine letter zonder accent of als cijfer. Leestekens
// en spaties worden overgeslagen. 0 = einde (ook bij `stop`).
char nextKey(const char *&p, char stop = 0) {
  static const char LATIN1[] = "aaaaaaaceeeeiiiidnooooo ouuuuy  aaaaaaaceeeeiiiidnooooo ouuuuy y";  // U+00C0-U+00FF
  while (*p && *p != stop) {
    unsigned char b = (unsigned char)*p++;
    if (b >= 'A' && b <= 'Z') return (char)(b + 32);
    if ((b >= 'a' && b <= 'z') || (b >= '0' && b <= '9')) return (char)b;
    if (b == 0xC3 && ((unsigned char)*p & 0xC0) == 0x80) {
      char k = LATIN1[(unsigned char)*p++ & 0x3F];
      if (k != ' ') return k;
    }
  }
  return 0;
}

bool startsWith(const char *text, const char *query, char stop = 0) {
  for (;;) {
    char q = nextKey(query);
    if (!q) return true;
    if (nextKey(text, stop) != q) return false;
  }
}

// Een van de andere namen ("a|b|c") begint met query.
bool aliasStartsWith(const char *names, const char *query) {
  while (*names) {
    if (startsWith(names, query, '|')) return true;
    while (*names && *names != '|') ++names;
    if (*names) ++names;
  }
  return false;
}

// Een woord na het eerste begint met query ("Haag" in "Den Haag").
bool wordStartsWith(const char *text, const char *query) {
  for (const char *p = text; *p; ++p)
    if ((*p == ' ' || *p == '-' || *p == '\'') && startsWith(p + 1, query)) return true;
  return false;
}

}  // namespace

int search(const char *query, Match *out, int max) {
  const char *q = query;
  if (!nextKey(q)) return 0;  // niets (of alleen leestekens) ingevuld
  int n = 0;
  for (int pass = 0; pass < 2; ++pass)
    for (int i = 0; i < AANTAL_PLAATSEN && n < max; ++i) {
      const Plaats &p = PLAATSEN[i];
      bool first = startsWith(p.naam, query) || aliasStartsWith(p.ook, query);
      if (pass == 0 ? first : !first && wordStartsWith(p.naam, query)) out[n++] = {p.naam, p.provincie, p.lat, p.lon};
    }
  for (int pass = 0; pass < 2; ++pass)
    for (int i = 0; i < AANTAL_STATIONS && n < max; ++i) {
      const Station &s = STATIONS[i];
      bool first = startsWith(s.naam, query);
      if (pass == 0 ? first : !first && wordStartsWith(s.naam, query)) out[n++] = {s.naam, "meetpunt", s.lat, s.lon};
    }
  return n;
}

const char *nearestName(double lat, double lon) {
  const double kx = cos(lat * M_PI / 180);  // op deze schaal is plat rekenen nauwkeurig genoeg
  const char *best = "";
  double bestD = 1e9;
  for (const Plaats &p : PLAATSEN) {
    double dx = (p.lon - lon) * kx, dy = p.lat - lat, d = dx * dx + dy * dy;
    if (d < bestD) {
      bestD = d;
      best = p.naam;
    }
  }
  return best;
}

}  // namespace plaatsen
