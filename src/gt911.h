// GT911 touchcontroller (I2C), gebruikt door beide boards.
#pragma once

#include <stdint.h>

namespace gt911 {

// Reset de GT911 met INT laag (adres 0x5D) en zoekt hem op de I2C-bus.
// setReset zet de resetlijn (die zit op beide boards op een IO-expander).
// Wire moet al gestart zijn.
bool begin(int intPin, void (*setReset)(bool high));

// Lees het eerste aanraakpunt. Coordinaten buiten width x height tellen niet.
bool read(uint16_t &x, uint16_t &y, int width, int height);

}  // namespace gt911
