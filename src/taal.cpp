#include "taal.h"

#include <string.h>

#include "taal_en.h"

namespace taal {

static int gekozen = NL;

void zet(int t) { gekozen = t == EN ? EN : NL; }
int huidig() { return gekozen; }

void decimaal(char *getal) {
  if (gekozen == EN) return;
  for (char *p = getal; *p; ++p)
    if (*p == '.') *p = ',';
}

}  // namespace taal

const char *L(const char *nl) {
  if (taal::gekozen == taal::NL) return nl;
  int lo = 0, hi = (int)(sizeof(TAAL_EN) / sizeof(TAAL_EN[0])) - 1;  // op volgorde: halveren
  while (lo <= hi) {
    int mid = (lo + hi) / 2;
    int d = strcmp(nl, TAAL_EN[mid][0]);
    if (d == 0) return TAAL_EN[mid][1];
    if (d < 0) hi = mid - 1;
    else lo = mid + 1;
  }
  return nl;
}
