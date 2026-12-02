#include "board.h"

#include <Arduino.h>
#include <Wire.h>
#include <string.h>

#include "esp_lcd_panel_ops.h"
#include "esp_idf_version.h"
#include "esp_lcd_panel_rgb.h"

namespace board {
namespace {

// ---- Pinnen ----------------------------------------------------------------
constexpr int PIN_I2C_SDA = 15;
constexpr int PIN_I2C_SCL = 7;

constexpr int PIN_LCD_SPI_MOSI = 1;  // alleen gebruikt voor de init van de ST7701S
constexpr int PIN_LCD_SPI_SCLK = 2;
constexpr int PIN_BACKLIGHT = 6;

constexpr int PIN_HSYNC = 38;
constexpr int PIN_VSYNC = 39;
constexpr int PIN_DE = 40;
constexpr int PIN_PCLK = 41;
// Volgorde B0..B4, G0..G5, R0..R4 (RGB565)
constexpr int PIN_DATA[16] = {5, 45, 48, 47, 21, 14, 13, 12, 11, 10, 9, 46, 3, 8, 18, 17};

constexpr int PIN_TOUCH_INT = 16;

// ---- TCA9554 IO-expander ---------------------------------------------------
constexpr uint8_t TCA9554_ADDR = 0x20;
constexpr uint8_t TCA9554_REG_OUTPUT = 0x01;
constexpr uint8_t TCA9554_REG_CONFIG = 0x03;
constexpr uint8_t EXIO_LCD_RESET = 1;
constexpr uint8_t EXIO_TOUCH_RESET = 2;
constexpr uint8_t EXIO_LCD_CS = 3;
constexpr uint8_t EXIO_BUZZER = 8;  // hoog = zoemer aan

// Begintoestand: alles hoog behalve de zoemer.
uint8_t exioState = 0xFF & ~(1u << (EXIO_BUZZER - 1));

void exioWriteReg(uint8_t reg, uint8_t value) {
  Wire.beginTransmission(TCA9554_ADDR);
  Wire.write(reg);
  Wire.write(value);
  Wire.endTransmission();
}

void exioSet(uint8_t pin, bool high) {
  uint8_t mask = 1u << (pin - 1);
  exioState = high ? (exioState | mask) : (exioState & ~mask);
  exioWriteReg(TCA9554_REG_OUTPUT, exioState);
}

// ---- ST7701S init via 9-bit 3-draads SPI (bit-bang) -------------------------
void spiWrite9(bool isData, uint8_t value) {
  uint16_t word = (isData ? 0x100 : 0) | value;
  for (int bit = 8; bit >= 0; --bit) {
    digitalWrite(PIN_LCD_SPI_SCLK, LOW);
    digitalWrite(PIN_LCD_SPI_MOSI, (word >> bit) & 1);
    delayMicroseconds(1);
    digitalWrite(PIN_LCD_SPI_SCLK, HIGH);
    delayMicroseconds(1);
  }
}

struct InitCmd {
  uint8_t cmd;
  uint8_t len;
  uint8_t delayMs;
  uint8_t data[16];
};

// Initialisatiereeks voor het 2,8 inch paneel, overgenomen uit de Waveshare demo.
const InitCmd ST7701S_INIT[] = {
    {0xFF, 5, 0, {0x77, 0x01, 0x00, 0x00, 0x13}},
    {0xEF, 1, 0, {0x08}},
    {0xFF, 5, 0, {0x77, 0x01, 0x00, 0x00, 0x10}},
    {0xC0, 2, 0, {0x3B, 0x00}},
    {0xC1, 2, 0, {0x10, 0x0C}},
    {0xC2, 2, 0, {0x07, 0x0A}},
    {0xC7, 1, 0, {0x00}},
    {0xCC, 1, 0, {0x10}},
    {0xCD, 1, 0, {0x08}},
    {0xB0, 16, 0, {0x05, 0x12, 0x98, 0x0E, 0x0F, 0x07, 0x07, 0x09, 0x09, 0x23, 0x05, 0x52, 0x0F, 0x67, 0x2C, 0x11}},
    {0xB1, 16, 0, {0x0B, 0x11, 0x97, 0x0C, 0x12, 0x06, 0x06, 0x08, 0x08, 0x22, 0x03, 0x51, 0x11, 0x66, 0x2B, 0x0F}},
    {0xFF, 5, 0, {0x77, 0x01, 0x00, 0x00, 0x11}},
    {0xB0, 1, 0, {0x5D}},
    {0xB1, 1, 0, {0x3E}},
    {0xB2, 1, 0, {0x81}},
    {0xB3, 1, 0, {0x80}},
    {0xB5, 1, 0, {0x4E}},
    {0xB7, 1, 0, {0x85}},
    {0xB8, 1, 0, {0x20}},
    {0xC1, 1, 0, {0x78}},
    {0xC2, 1, 0, {0x78}},
    {0xD0, 1, 0, {0x88}},
    {0xE0, 3, 0, {0x00, 0x00, 0x02}},
    {0xE1, 11, 0, {0x06, 0x30, 0x08, 0x30, 0x05, 0x30, 0x07, 0x30, 0x00, 0x33, 0x33}},
    {0xE2, 12, 0, {0x11, 0x11, 0x33, 0x33, 0xF4, 0x00, 0x00, 0x00, 0xF4, 0x00, 0x00, 0x00}},
    {0xE3, 4, 0, {0x00, 0x00, 0x11, 0x11}},
    {0xE4, 2, 0, {0x44, 0x44}},
    {0xE5, 16, 0, {0x0D, 0xF5, 0x30, 0xF0, 0x0F, 0xF7, 0x30, 0xF0, 0x09, 0xF1, 0x30, 0xF0, 0x0B, 0xF3, 0x30, 0xF0}},
    {0xE6, 4, 0, {0x00, 0x00, 0x11, 0x11}},
    {0xE7, 2, 0, {0x44, 0x44}},
    {0xE8, 16, 0, {0x0C, 0xF4, 0x30, 0xF0, 0x0E, 0xF6, 0x30, 0xF0, 0x08, 0xF0, 0x30, 0xF0, 0x0A, 0xF2, 0x30, 0xF0}},
    {0xE9, 2, 0, {0x36, 0x01}},
    {0xEB, 7, 0, {0x00, 0x01, 0xE4, 0xE4, 0x44, 0x88, 0x40}},
    {0xED, 16, 0, {0xFF, 0x10, 0xAF, 0x76, 0x54, 0x2B, 0xCF, 0xFF, 0xFF, 0xFC, 0xB2, 0x45, 0x67, 0xFA, 0x01, 0xFF}},
    {0xEF, 6, 0, {0x08, 0x08, 0x08, 0x45, 0x3F, 0x54}},
    {0xFF, 5, 0, {0x77, 0x01, 0x00, 0x00, 0x00}},
    {0x11, 0, 120, {}},  // sleep out
    {0x3A, 1, 0, {0x66}},
    {0x36, 1, 0, {0x00}},
    {0x35, 1, 0, {0x00}},
    {0x29, 0, 0, {}},  // display on
};

void st7701sInit() {
  pinMode(PIN_LCD_SPI_MOSI, OUTPUT);
  pinMode(PIN_LCD_SPI_SCLK, OUTPUT);
  digitalWrite(PIN_LCD_SPI_SCLK, HIGH);

  exioSet(EXIO_LCD_RESET, false);
  delay(10);
  exioSet(EXIO_LCD_RESET, true);
  delay(120);

  exioSet(EXIO_LCD_CS, false);
  for (const InitCmd &c : ST7701S_INIT) {
    spiWrite9(false, c.cmd);
    for (uint8_t i = 0; i < c.len; ++i) spiWrite9(true, c.data[i]);
    if (c.delayMs) delay(c.delayMs);
  }
  exioSet(EXIO_LCD_CS, true);
}

// ---- RGB-paneel --------------------------------------------------------------
esp_lcd_panel_handle_t panel = nullptr;

bool rgbPanelInit() {
  esp_lcd_rgb_panel_config_t cfg;
  memset(&cfg, 0, sizeof(cfg));
  cfg.clk_src = LCD_CLK_SRC_DEFAULT;
  cfg.timings.pclk_hz = 18 * 1000 * 1000;
  cfg.timings.h_res = LCD_WIDTH;
  cfg.timings.v_res = LCD_HEIGHT;
  cfg.timings.hsync_back_porch = 10;
  cfg.timings.hsync_front_porch = 50;
  cfg.timings.hsync_pulse_width = 8;
  cfg.timings.vsync_back_porch = 18;
  cfg.timings.vsync_front_porch = 8;
  cfg.timings.vsync_pulse_width = 2;
  cfg.timings.flags.pclk_active_neg = false;
  cfg.data_width = 16;
  cfg.num_fbs = 1;
  // Bounce buffers in intern RAM voorkomen beeldverschuiving als wifi druk is.
  cfg.bounce_buffer_size_px = 10 * LCD_WIDTH;
#if ESP_IDF_VERSION >= ESP_IDF_VERSION_VAL(5, 3, 0)
  cfg.dma_burst_size = 64;
#else
  cfg.psram_trans_align = 64;
#endif
  cfg.hsync_gpio_num = PIN_HSYNC;
  cfg.vsync_gpio_num = PIN_VSYNC;
  cfg.de_gpio_num = PIN_DE;
  cfg.pclk_gpio_num = PIN_PCLK;
  cfg.disp_gpio_num = -1;
  for (int i = 0; i < 16; ++i) cfg.data_gpio_nums[i] = PIN_DATA[i];
  cfg.flags.fb_in_psram = 1;

  if (esp_lcd_new_rgb_panel(&cfg, &panel) != ESP_OK) return false;
  if (esp_lcd_panel_reset(panel) != ESP_OK) return false;
  if (esp_lcd_panel_init(panel) != ESP_OK) return false;
  return true;
}

// ---- GT911 touch ---------------------------------------------------------------
uint8_t touchAddr = 0;

bool gt911Probe(uint8_t addr) {
  Wire.beginTransmission(addr);
  return Wire.endTransmission() == 0;
}

void gt911Init() {
  // Reset met INT laag selecteert I2C-adres 0x5D.
  pinMode(PIN_TOUCH_INT, OUTPUT);
  digitalWrite(PIN_TOUCH_INT, LOW);
  exioSet(EXIO_TOUCH_RESET, false);
  delay(20);
  exioSet(EXIO_TOUCH_RESET, true);
  delay(60);
  pinMode(PIN_TOUCH_INT, INPUT);
  delay(50);

  if (gt911Probe(0x5D)) touchAddr = 0x5D;
  else if (gt911Probe(0x14)) touchAddr = 0x14;
  Serial.printf("[touch] GT911 %s (0x%02X)\n", touchAddr ? "gevonden" : "niet gevonden", touchAddr);
}

bool gt911Read(uint16_t reg, uint8_t *buf, size_t len) {
  Wire.beginTransmission(touchAddr);
  Wire.write(reg >> 8);
  Wire.write(reg & 0xFF);
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(touchAddr, (uint8_t)len) != len) return false;
  for (size_t i = 0; i < len; ++i) buf[i] = Wire.read();
  return true;
}

void gt911Write(uint16_t reg, uint8_t value) {
  Wire.beginTransmission(touchAddr);
  Wire.write(reg >> 8);
  Wire.write(reg & 0xFF);
  Wire.write(value);
  Wire.endTransmission();
}

}  // namespace

bool begin(uint8_t backlightPercent) {
  Wire.begin(PIN_I2C_SDA, PIN_I2C_SCL, 400000);

  // Alle IO-expanderpinnen als uitgang; zoemer uit.
  exioWriteReg(TCA9554_REG_OUTPUT, exioState);
  exioWriteReg(TCA9554_REG_CONFIG, 0x00);

  ledcAttach(PIN_BACKLIGHT, 5000, 10);
  setBacklight(0);

  st7701sInit();
  bool ok = rgbPanelInit();
  gt911Init();

  setBacklight(backlightPercent);
  return ok;
}

void drawBitmap(int x1, int y1, int x2, int y2, const void *pixels) {
  if (!panel) return;
  esp_lcd_panel_draw_bitmap(panel, x1, y1, x2 + 1, y2 + 1, pixels);
}

void setBacklight(uint8_t percent) {
  if (percent > 100) percent = 100;
  ledcWrite(PIN_BACKLIGHT, (uint32_t)percent * 1023 / 100);
}

bool readTouch(uint16_t &x, uint16_t &y) {
  if (!touchAddr) return false;
  static bool lastTouched = false;
  static uint16_t lastX = 0, lastY = 0;

  uint8_t status = 0;
  if (!gt911Read(0x814E, &status, 1)) return false;
  if (!(status & 0x80)) {  // nog geen nieuwe meting: vorige toestand aanhouden
    x = lastX;
    y = lastY;
    return lastTouched;
  }

  bool touched = false;
  uint8_t points = status & 0x0F;
  if (points > 0 && points <= 5) {
    uint8_t p[4];
    if (gt911Read(0x8150, p, 4)) {
      x = p[0] | (p[1] << 8);
      y = p[2] | (p[3] << 8);
      touched = x < LCD_WIDTH && y < LCD_HEIGHT;
    }
  }
  gt911Write(0x814E, 0);  // buffer vrijgeven
  lastTouched = touched;
  if (touched) {
    lastX = x;
    lastY = y;
  }
  return touched;
}

}  // namespace board
