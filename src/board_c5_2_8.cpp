// Waveshare ESP32-C5-Touch-LCD-2.8: 240x320 ST7789-scherm via SPI, CST3530
// touch en een CH32V003 als IO-expander (resets en achtergrondverlichting).
// Pinnen, registers en de init-reeks komen uit de Arduino-voorbeelden van
// Waveshare (github.com/waveshareteam/ESP32-C5-Touch-LCD-2.8, board_config).
//
// Het paneel staat rechtop (240x320); de firmware draait het beeld liggend
// (320x240) met de rotatie van LVGL, die ook de touch meedraait. Zie main.cpp.
#include "board.h"
#if defined(BOARD_WAVESHARE_C5_2_8)

#include <Arduino.h>
#include <SPI.h>
#include <Wire.h>

namespace board {
namespace {

// ---- Pinnen ----------------------------------------------------------------
constexpr int PIN_I2C_SDA = 0;
constexpr int PIN_I2C_SCL = 1;
constexpr int PIN_LCD_SCLK = 6;
constexpr int PIN_LCD_MOSI = 7;
constexpr int PIN_LCD_DC = 9;
constexpr int PIN_LCD_CS = 10;
constexpr int PIN_SD_CS = 23;  // SD-kaart op dezelfde SPI-bus: altijd hoog houden
constexpr uint32_t SPI_HZ = 80000000;

// ---- CH32V003 IO-expander (I2C 0x24) ----------------------------------------
constexpr uint8_t EXIO_ADDR = 0x24;
constexpr uint8_t EXIO_REG_MODE = 0x02;    // bit = 1: uitgang
constexpr uint8_t EXIO_REG_OUTPUT = 0x03;  // uitgangen
constexpr uint8_t EXIO_REG_PWM = 0x05;     // achtergrondverlichting 0-255
constexpr uint8_t EXIO_TOUCH_RESET = 0;
constexpr uint8_t EXIO_LCD_RESET = 1;
constexpr uint8_t EXIO_AMP = 3;  // versterker van de luidspreker (uit laten)

uint8_t exioOut = (1u << EXIO_TOUCH_RESET) | (1u << EXIO_LCD_RESET);

bool exioWrite(uint8_t reg, uint8_t value) {
  Wire.beginTransmission(EXIO_ADDR);
  Wire.write(reg);
  Wire.write(value);
  return Wire.endTransmission() == 0;
}

void exioSet(uint8_t pin, bool high) {
  exioOut = high ? (exioOut | (1u << pin)) : (exioOut & ~(1u << pin));
  exioWrite(EXIO_REG_OUTPUT, exioOut);
}

// ---- CST3530 touch (I2C 0x58, registers van 32 bits) -----------------------
constexpr uint8_t TOUCH_ADDR = 0x58;
constexpr uint32_t TOUCH_REG_DATA = 0xD0070000;
constexpr uint32_t TOUCH_REG_NEXT = 0xD0070900;  // tweede vinger en verder, 5 bytes per vinger
constexpr uint32_t TOUCH_REG_END = 0xD00002AB;
bool touchOk = false;

void touchStart(uint32_t reg) {
  Wire.beginTransmission(TOUCH_ADDR);
  Wire.write((uint8_t)(reg >> 24));
  Wire.write((uint8_t)(reg >> 16));
  Wire.write((uint8_t)(reg >> 8));
  Wire.write((uint8_t)reg);
}

bool touchRead(uint32_t reg, uint8_t *buf, size_t len) {
  touchStart(reg);
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(TOUCH_ADDR, (uint8_t)len) != len) return false;
  for (size_t i = 0; i < len; ++i) buf[i] = Wire.read();
  return true;
}

void touchEnd() {
  touchStart(TOUCH_REG_END);
  Wire.endTransmission();
}

// ---- ST7789 via SPI ----------------------------------------------------------
SPIClass lcdSpi(FSPI);

void lcdCommand(uint8_t cmd, const uint8_t *data = nullptr, size_t len = 0) {
  lcdSpi.beginTransaction(SPISettings(SPI_HZ, MSBFIRST, SPI_MODE0));
  digitalWrite(PIN_LCD_CS, LOW);
  digitalWrite(PIN_LCD_DC, LOW);
  lcdSpi.transfer(cmd);
  if (len) {
    digitalWrite(PIN_LCD_DC, HIGH);
    lcdSpi.writeBytes(data, len);
  }
  digitalWrite(PIN_LCD_CS, HIGH);
  lcdSpi.endTransaction();
}

void lcdInit() {
  // Init-reeks van Waveshare. B0 = 00 E8: pixels in little-endian, zodat de
  // RGB565-buffers van LVGL zonder omwisselen verstuurd kunnen worden.
  struct Cmd {
    uint8_t cmd, len;
    uint8_t data[14];
  };
  static const Cmd init[] = {
      {0x36, 1, {0x00}},
      {0x3A, 1, {0x05}},
      {0xB0, 2, {0x00, 0xE8}},
      {0xB2, 5, {0x0C, 0x0C, 0x00, 0x33, 0x33}},
      {0xB7, 1, {0x75}},
      {0xBB, 1, {0x1A}},
      {0xC0, 1, {0x2C}},
      {0xC2, 2, {0x01, 0xFF}},
      {0xC3, 1, {0x13}},
      {0xC4, 1, {0x20}},
      {0xC6, 1, {0x0F}},
      {0xD0, 2, {0xA4, 0xA1}},
      {0xD6, 1, {0xA1}},
      {0xE0, 14, {0xD0, 0x0D, 0x14, 0x0D, 0x0D, 0x09, 0x38, 0x44, 0x4E, 0x3A, 0x17, 0x18, 0x2F, 0x30}},
      {0xE1, 14, {0xD0, 0x09, 0x0F, 0x08, 0x07, 0x14, 0x37, 0x44, 0x4D, 0x38, 0x15, 0x16, 0x2C, 0x2E}},
      {0x21, 0, {}},  // kleuren inverteren (IPS-paneel)
  };
  lcdCommand(0x11);  // uit slaapstand
  delay(120);
  for (const Cmd &c : init) lcdCommand(c.cmd, c.data, c.len);
  lcdCommand(0x29);  // beeld aan
}

}  // namespace

bool begin(uint8_t backlightPercent) {
  Wire.begin(PIN_I2C_SDA, PIN_I2C_SCL, 400000);

  // Resets losgelaten, versterker uit, verlichting uit tot het beeld klaar is.
  bool ok = exioWrite(EXIO_REG_OUTPUT, exioOut) &&
            exioWrite(EXIO_REG_MODE, (1u << EXIO_TOUCH_RESET) | (1u << EXIO_LCD_RESET) | (1u << EXIO_AMP));
  if (!ok) Serial.println("[scherm] IO-expander (CH32V003) reageert niet");
  exioWrite(EXIO_REG_PWM, 0);

  pinMode(PIN_SD_CS, OUTPUT);
  digitalWrite(PIN_SD_CS, HIGH);
  pinMode(PIN_LCD_CS, OUTPUT);
  pinMode(PIN_LCD_DC, OUTPUT);
  digitalWrite(PIN_LCD_CS, HIGH);
  digitalWrite(PIN_LCD_DC, HIGH);
  lcdSpi.begin(PIN_LCD_SCLK, -1, PIN_LCD_MOSI, -1);

  exioSet(EXIO_LCD_RESET, false);
  delay(50);
  exioSet(EXIO_LCD_RESET, true);
  delay(120);
  lcdInit();

  exioSet(EXIO_TOUCH_RESET, false);
  delay(100);
  exioSet(EXIO_TOUCH_RESET, true);
  delay(300);
  Wire.beginTransmission(TOUCH_ADDR);
  touchOk = Wire.endTransmission() == 0;
  Serial.printf("[touch] CST3530 %s\n", touchOk ? "gevonden" : "niet gevonden");

  setBacklight(backlightPercent);
  return ok;
}

void drawBitmap(int x1, int y1, int x2, int y2, const void *pixels) {
  const uint8_t ca[4] = {(uint8_t)(x1 >> 8), (uint8_t)x1, (uint8_t)(x2 >> 8), (uint8_t)x2};
  const uint8_t ra[4] = {(uint8_t)(y1 >> 8), (uint8_t)y1, (uint8_t)(y2 >> 8), (uint8_t)y2};
  lcdCommand(0x2A, ca, 4);
  lcdCommand(0x2B, ra, 4);
  lcdCommand(0x2C, (const uint8_t *)pixels, (size_t)(x2 - x1 + 1) * (y2 - y1 + 1) * 2);
}

void setBacklight(uint8_t percent) {
  static int last = -1;  // alleen schrijven bij een wijziging
  if (percent > 100) percent = 100;
  if (percent == last) return;
  last = percent;
  exioWrite(EXIO_REG_PWM, (uint8_t)(percent * 255 / 100));
}

int readTouches(uint16_t *xs, uint16_t *ys, int max) {
  if (!touchOk || max <= 0) return 0;
  // Eerste vinger in bytes 4-8; de volgende komen uit TOUCH_REG_NEXT.
  uint8_t buf[9 + 5];
  if (!touchRead(TOUCH_REG_DATA, buf, 9)) return 0;
  int points = buf[3] & 0x0F;
  if (points == 0 || points > 5 || (buf[8] & 0xF0) == 0) {
    touchEnd();
    return 0;
  }
  if (points > max) points = max;
  if (points > 2) points = 2;
  if (points == 2 && !touchRead(TOUCH_REG_NEXT, buf + 9, 5)) points = 1;
  touchEnd();
  for (int i = 0; i < points; ++i) {
    const uint8_t *p = buf + i * 5;
    uint16_t tx = ((p[7] & 0x0F) << 8) | p[4];
    uint16_t ty = ((p[7] & 0xF0) << 4) | p[5];
    xs[i] = tx < LCD_WIDTH ? tx : LCD_WIDTH - 1;
    ys[i] = ty < LCD_HEIGHT ? ty : LCD_HEIGHT - 1;
  }
  return points;
}

}  // namespace board

#endif  // BOARD_WAVESHARE_C5_2_8
