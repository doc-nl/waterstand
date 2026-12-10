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

int readPoints(uint16_t *xs, uint16_t *ys, int max, int width, int height) {
  if (!addr) return 0;
  constexpr int KEEP = 2;
  static int lastCount = 0;
  static uint16_t lastX[KEEP], lastY[KEEP];
  if (max > KEEP) max = KEEP;

  uint8_t status = 0;
  if (!readReg(0x814E, &status, 1)) return 0;
  if (!(status & 0x80)) {  // nog geen nieuwe meting: vorige toestand aanhouden
    int n = lastCount < max ? lastCount : max;
    for (int i = 0; i < n; ++i) {
      xs[i] = lastX[i];
      ys[i] = lastY[i];
    }
    return n;
  }

  int count = 0;
  uint8_t points = status & 0x0F;
  if (points > 0 && points <= 5) {
    // Per punt 8 bytes vanaf 0x814F: id, x (2), y (2), grootte (2), reserve
    uint8_t p[8 * KEEP];
    int want = points < KEEP ? points : KEEP;
    if (readReg(0x814F, p, 8 * want)) {
      for (int i = 0; i < want; ++i) {
        uint16_t x = p[8 * i + 1] | (p[8 * i + 2] << 8);
        uint16_t y = p[8 * i + 3] | (p[8 * i + 4] << 8);
        if (x < width && y < height) {
          lastX[count] = x;
          lastY[count] = y;
          ++count;
        }
      }
    }
  }
  writeReg(0x814E, 0);  // buffer vrijgeven
  lastCount = count;
  int n = count < max ? count : max;
  for (int i = 0; i < n; ++i) {
    xs[i] = lastX[i];
    ys[i] = lastY[i];
  }
  return n;
}

}  // namespace gt911
