#include "gt911.h"

#include <Arduino.h>
#include <Wire.h>

namespace gt911 {
namespace {

uint8_t addr = 0;

bool probe(uint8_t a) {
  Wire.beginTransmission(a);
  return Wire.endTransmission() == 0;
}

bool readReg(uint16_t reg, uint8_t *buf, size_t len) {
  Wire.beginTransmission(addr);
  Wire.write(reg >> 8);
  Wire.write(reg & 0xFF);
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(addr, (uint8_t)len) != len) return false;
  for (size_t i = 0; i < len; ++i) buf[i] = Wire.read();
  return true;
}

void writeReg(uint16_t reg, uint8_t value) {
  Wire.beginTransmission(addr);
  Wire.write(reg >> 8);
  Wire.write(reg & 0xFF);
  Wire.write(value);
  Wire.endTransmission();
}

}  // namespace

bool begin(int intPin, void (*setReset)(bool high)) {
  // Reset met INT laag selecteert I2C-adres 0x5D.
  pinMode(intPin, OUTPUT);
  digitalWrite(intPin, LOW);
  setReset(false);
  delay(20);
  setReset(true);
  delay(60);
  pinMode(intPin, INPUT);
  delay(50);

  if (probe(0x5D)) addr = 0x5D;
  else if (probe(0x14)) addr = 0x14;
  Serial.printf("[touch] GT911 %s (0x%02X)\n", addr ? "gevonden" : "niet gevonden", addr);
  return addr != 0;
}

bool read(uint16_t &x, uint16_t &y, int width, int height) {
  if (!addr) return false;
  static bool lastTouched = false;
  static uint16_t lastX = 0, lastY = 0;

  uint8_t status = 0;
  if (!readReg(0x814E, &status, 1)) return false;
  if (!(status & 0x80)) {  // nog geen nieuwe meting: vorige toestand aanhouden
    x = lastX;
    y = lastY;
    return lastTouched;
  }

  bool touched = false;
  uint8_t points = status & 0x0F;
  if (points > 0 && points <= 5) {
    uint8_t p[4];
    if (readReg(0x8150, p, 4)) {
      x = p[0] | (p[1] << 8);
      y = p[2] | (p[3] << 8);
      touched = x < width && y < height;
    }
  }
  writeReg(0x814E, 0);  // buffer vrijgeven
  lastTouched = touched;
  if (touched) {
    lastX = x;
    lastY = y;
  }
  return touched;
}

}  // namespace gt911
