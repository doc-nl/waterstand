// Hardware van de Waveshare ESP32-S3-Touch-LCD-2.8C:
// ST7701S rond RGB-scherm (480x480), GT911 touch en TCA9554 IO-expander.
// Pinnen komen uit de Waveshare wiki en de demo-code van Waveshare.
#pragma once

#include <stdint.h>
#include <stddef.h>

namespace board {

constexpr int LCD_WIDTH = 480;
constexpr int LCD_HEIGHT = 480;

// Zet I2C, IO-expander, scherm en achtergrondverlichting aan.
// Geeft false terug als het scherm niet gestart kon worden.
bool begin(uint8_t backlightPercent);

// Kopieer een rechthoek (x1..x2, y1..y2 inclusief) RGB565-pixels naar het scherm.
void drawBitmap(int x1, int y1, int x2, int y2, const void *pixels);

void setBacklight(uint8_t percent);

// Lees de touch. Geeft true en de coordinaten terug als het scherm wordt aangeraakt.
bool readTouch(uint16_t &x, uint16_t &y);

}  // namespace board
