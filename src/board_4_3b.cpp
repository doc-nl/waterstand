// Waveshare ESP32-S3-Touch-LCD-4.3B: rechthoekig 800x480 RGB-paneel (ST7262),
// GT911 touch en CH422G IO-expander.
// Pinnen en timing komen uit de Waveshare wiki en de boardconfiguratie in
// ESP32_Display_Panel (BOARD_WAVESHARE_ESP32_S3_TOUCH_LCD_4_3_B.h).
#include "board.h"
#if defined(BOARD_WAVESHARE_4_3B)

#include <Arduino.h>
#include <Wire.h>
#include <string.h>

#include "esp_idf_version.h"
#include "esp_lcd_panel_ops.h"
#include "esp_lcd_panel_rgb.h"
#include "gt911.h"

namespace board {
namespace {

// ---- Pinnen ----------------------------------------------------------------
constexpr int PIN_I2C_SDA = 8;
constexpr int PIN_I2C_SCL = 9;

constexpr int PIN_HSYNC = 46;
constexpr int PIN_VSYNC = 3;
constexpr int PIN_DE = 5;
constexpr int PIN_PCLK = 7;
// Volgorde B3..B7, G2..G7, R3..R7 (RGB565)
constexpr int PIN_DATA[16] = {14, 38, 18, 17, 10, 39, 0, 45, 48, 47, 21, 1, 2, 42, 41, 40};

constexpr int PIN_TOUCH_INT = 4;

// ---- CH422G IO-expander ----------------------------------------------------
// De CH422G heeft geen registers: elk I2C-adres is een eigen opdracht.
constexpr uint8_t CH422G_SET = 0x24;  // systeeminstelling; bit 0 = IO0-7 als uitgang
constexpr uint8_t CH422G_IO = 0x38;   // uitgangen IO0-7
constexpr uint8_t EXIO_TOUCH_RESET = 1;
constexpr uint8_t EXIO_BACKLIGHT = 2;  // DISP: achtergrondverlichting aan/uit
constexpr uint8_t EXIO_LCD_RESET = 3;
// EXIO4 = SD_CS (hoog = kaart niet gekozen)

// Begintoestand: alles hoog behalve de achtergrondverlichting.
uint8_t exioState = 0xFF & ~(1u << EXIO_BACKLIGHT);

void ch422gWrite(uint8_t cmd, uint8_t value) {
  Wire.beginTransmission(cmd);
  Wire.write(value);
  Wire.endTransmission();
}

void exioSet(uint8_t pin, bool high) {
  uint8_t mask = 1u << pin;
  exioState = high ? (exioState | mask) : (exioState & ~mask);
  ch422gWrite(CH422G_IO, exioState);
}

// ---- RGB-paneel --------------------------------------------------------------
esp_lcd_panel_handle_t panel = nullptr;

bool rgbPanelInit() {
  esp_lcd_rgb_panel_config_t cfg;
  memset(&cfg, 0, sizeof(cfg));
  cfg.clk_src = LCD_CLK_SRC_DEFAULT;
  cfg.timings.pclk_hz = 16 * 1000 * 1000;
  cfg.timings.h_res = LCD_WIDTH;
  cfg.timings.v_res = LCD_HEIGHT;
  cfg.timings.hsync_pulse_width = 4;
  cfg.timings.hsync_back_porch = 8;
  cfg.timings.hsync_front_porch = 8;
  cfg.timings.vsync_pulse_width = 4;
  cfg.timings.vsync_back_porch = 8;
  cfg.timings.vsync_front_porch = 8;
  cfg.timings.flags.pclk_active_neg = true;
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

}  // namespace

bool begin(uint8_t backlightPercent) {
  Wire.begin(PIN_I2C_SDA, PIN_I2C_SCL, 400000);

  // IO0-7 als uitgang, achtergrondverlichting nog uit.
  ch422gWrite(CH422G_SET, 0x01);
  ch422gWrite(CH422G_IO, exioState);

  // Het paneel (ST7262) heeft geen init-reeks nodig, alleen een reset.
  exioSet(EXIO_LCD_RESET, false);
  delay(10);
  exioSet(EXIO_LCD_RESET, true);
  delay(100);

  bool ok = rgbPanelInit();
  gt911::begin(PIN_TOUCH_INT, [](bool high) { exioSet(EXIO_TOUCH_RESET, high); });

  setBacklight(backlightPercent);
  return ok;
}

void drawBitmap(int x1, int y1, int x2, int y2, const void *pixels) {
  if (!panel) return;
  esp_lcd_panel_draw_bitmap(panel, x1, y1, x2 + 1, y2 + 1, pixels);
}

void setBacklight(uint8_t percent) {
  static int8_t on = -1;  // alleen schrijven bij een wijziging
  if (on == (percent > 0)) return;
  on = percent > 0;
  exioSet(EXIO_BACKLIGHT, on);
}

int readTouches(uint16_t *xs, uint16_t *ys, int max) {
  return gt911::readPoints(xs, ys, max, LCD_WIDTH, LCD_HEIGHT);
}

}  // namespace board

#endif  // BOARD_WAVESHARE_4_3B
