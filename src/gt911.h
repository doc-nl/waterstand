// GT911 touchcontroller (I2C), gebruikt door beide boards.
#pragma once

#include <stdint.h>

namespace gt911 {

// Reset de GT911 met INT laag (adres 0x5D) en zoekt hem op de I2C-bus.
// setReset zet de resetlijn (die zit op beide boards op een IO-expander).
// Wire moet al gestart zijn.
bool begin(int intPin, void (*setReset)(bool high));

// Lees tot `max` aanraakpunten (de GT911 kent er 5). Geeft het aantal terug;
// punten buiten width x height tellen niet. Zonder nieuwe meting van de GT911
// komen de vorige punten terug.
int readPoints(uint16_t *xs, uint16_t *ys, int max, int width, int height);

}  // namespace gt911
