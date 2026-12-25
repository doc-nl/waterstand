// Taal van de teksten op het scherm. In de code staan ze in het Nederlands: L("..."). De Engelse
// staan in vertalingen/en.txt; tools/vertalingen.py maakt daar src/taal_en.h van en meldt wat ontbreekt.
#pragma once

#include <stddef.h>

namespace taal {

enum Taal { NL = 0, EN = 1 };
void zet(int taal);
int huidig();

// Decimale komma of punt in een getal ("6.2" -> "6,2"), volgens de taal.
void decimaal(char *getal);

}  // namespace taal

// De tekst in de gekozen taal. Zonder vertaling blijft het Nederlands.
const char *L(const char *nl);
