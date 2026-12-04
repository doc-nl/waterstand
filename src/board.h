// Hardware van het scherm. Welk board wordt gebouwd kies je met de
// PlatformIO-environment (zie platformio.ini), die BOARD_WAVESHARE_... zet:
//   waveshare-2_8c  ESP32-S3-Touch-LCD-2.8C, rond 480x480 (board_2_8c.cpp)
//   waveshare-4_3b  ESP32-S3-Touch-LCD-4.3B, rechthoekig 800x480 (board_4_3b.cpp)
// De rest van de firmware gebruikt alleen de functies hieronder.
#pragma once

#include <stdint.h>
#include <stddef.h>

#if !defined(BOARD_WAVESHARE_2_8C) && !defined(BOARD_WAVESHARE_4_3B)
#define BOARD_WAVESHARE_2_8C
#endif

namespace board {

#if defined(BOARD_WAVESHARE_4_3B)
constexpr int LCD_WIDTH = 800;
constexpr int LCD_HEIGHT = 480;
// De achtergrondverlichting kan alleen aan of uit; helderheid wordt in
// software gedaan door de kleuren donkerder te maken.
constexpr bool HW_DIMMING = false;
#else
constexpr int LCD_WIDTH = 480;
constexpr int LCD_HEIGHT = 480;
constexpr bool HW_DIMMING = true;
#endif

// Zet I2C, IO-expander, scherm en achtergrondverlichting aan.
// Geeft false terug als het scherm niet gestart kon worden.
bool begin(uint8_t backlightPercent);

// Kopieer een rechthoek (x1..x2, y1..y2 inclusief) RGB565-pixels naar het scherm.
void drawBitmap(int x1, int y1, int x2, int y2, const void *pixels);

// Helderheid in procenten. Zonder HW_DIMMING: 0 = uit, anders aan.
void setBacklight(uint8_t percent);

// Lees de touch: tot `max` vingers. Geeft het aantal terug (0 = niet aangeraakt).
int readTouches(uint16_t *xs, uint16_t *ys, int max);

}  // namespace board
