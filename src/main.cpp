// Waterstand ESP32: toont de waterstand van het dichtstbijzijnde
// Rijkswaterstaat-meetpunt op de Waveshare ESP32-S3-Touch-LCD-2.8C.
//
// SPDX-License-Identifier: GPL-3.0-or-later

#include <Arduino.h>
#include <Preferences.h>
#include <WiFi.h>
#include <esp_heap_caps.h>
#include <lvgl.h>

#include "board.h"
#include "config.h"
#include "rws.h"
#include "ui.h"
#include "waterdata.h"

namespace {

// ---- Gedeelde toestand tussen de ophaaltaak en de UI-lus -------------------------
SemaphoreHandle_t lock;
waterdata::Data fetched;  // laatste resultaat van de ophaaltaak
bool fetchedNew = false;
char statusText[96] = "";
bool statusIsError = false;
bool statusNew = false;

void setStatus(const char *text, bool isError = false) {
  xSemaphoreTake(lock, portMAX_DELAY);
  strlcpy(statusText, text, sizeof(statusText));
  statusIsError = isError;
  statusNew = true;
  xSemaphoreGive(lock);
  Serial.printf("[status] %s\n", text);
}

const char *stationCode = nullptr;
Preferences prefs;

// ---- LVGL-koppeling ----------------------------------------------------------------
lv_disp_draw_buf_t drawBuf;
lv_disp_drv_t dispDrv;
lv_indev_drv_t indevDrv;

void flushCb(lv_disp_drv_t *drv, const lv_area_t *area, lv_color_t *pixels) {
  board::drawBitmap(area->x1, area->y1, area->x2, area->y2, pixels);
  lv_disp_flush_ready(drv);
}

void touchCb(lv_indev_drv_t *, lv_indev_data_t *data) {
  uint16_t x, y;
  if (board::readTouch(x, y)) {
    data->point.x = x;
    data->point.y = y;
    data->state = LV_INDEV_STATE_PR;
  } else {
    data->state = LV_INDEV_STATE_REL;
  }
}

void lvglBegin() {
  lv_init();
  const size_t lines = 48;
  const size_t bytes = board::LCD_WIDTH * lines * sizeof(lv_color_t);
  void *buf = heap_caps_malloc(bytes, MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
  if (!buf) buf = heap_caps_malloc(bytes, MALLOC_CAP_SPIRAM);
  lv_disp_draw_buf_init(&drawBuf, buf, nullptr, board::LCD_WIDTH * lines);

  lv_disp_drv_init(&dispDrv);
  dispDrv.hor_res = board::LCD_WIDTH;
  dispDrv.ver_res = board::LCD_HEIGHT;
  dispDrv.flush_cb = flushCb;
  dispDrv.draw_buf = &drawBuf;
  lv_disp_drv_register(&dispDrv);

  lv_indev_drv_init(&indevDrv);
  indevDrv.type = LV_INDEV_TYPE_POINTER;
  indevDrv.read_cb = touchCb;
  lv_indev_drv_register(&indevDrv);
}

// ---- Instellingen bewaren ------------------------------------------------------------
void onWindowChanged(int back, int ahead) {
  prefs.putUChar("terug", back);
  prefs.putUChar("vooruit", ahead);
}

// ---- Ophaaltaak (draait los van de UI zodat het scherm blijft reageren) -----------
void fetchTask(void *) {
  static waterdata::Data data;  // te groot voor de stack van de taak
  for (;;) {
    if (WiFi.status() != WL_CONNECTED) {
      setStatus("Verbinden met wifi...");
      while (WiFi.status() != WL_CONNECTED) vTaskDelay(pdMS_TO_TICKS(500));
    }
    if (time(nullptr) < 1700000000) {
      setStatus("Tijd ophalen...");
      while (time(nullptr) < 1700000000) vTaskDelay(pdMS_TO_TICKS(500));
    }

    String error;
    if (rws::fetchAll(stationCode, time(nullptr), data, error)) {
      xSemaphoreTake(lock, portMAX_DELAY);
      fetched = data;
      fetchedNew = true;
      xSemaphoreGive(lock);
      vTaskDelay(pdMS_TO_TICKS(REFRESH_MINUTES * 60 * 1000UL));
    } else {
      String msg = "Ophalen mislukt (" + error + ")";
      setStatus(msg.c_str(), true);
      vTaskDelay(pdMS_TO_TICKS(60 * 1000UL));  // na een minuut opnieuw proberen
    }
  }
}

}  // namespace

void setup() {
  Serial.begin(115200);
  delay(200);
  Serial.println("\nWaterstand ESP32");
  lock = xSemaphoreCreateMutex();

  if (!board::begin(BACKLIGHT_PERCENT)) Serial.println("[scherm] initialisatie mislukt");
  lvglBegin();

  // Meetpunt kiezen
  const Station *st = waterdata::findStation(STATION_CODE);
  const char *name = nullptr;
  if (st) {
    stationCode = st->code;
    name = st->naam;
  } else if (strlen(STATION_CODE) > 0) {
    stationCode = STATION_CODE;  // code staat niet in de lijst; toch proberen
    name = STATION_CODE;
  } else {
    double km = 0;
    st = waterdata::nearestStation(LOCATION_LAT, LOCATION_LON, &km);
    stationCode = st->code;
    name = st->naam;
    Serial.printf("[meetpunt] dichtstbijzijnde: %s (%.1f km)\n", st->naam, km);
  }

  prefs.begin("waterstand", false);
  int back = constrain(prefs.getUChar("terug", DEFAULT_HOURS_BACK), 1, waterdata::MAX_HOURS);
  int ahead = constrain(prefs.getUChar("vooruit", DEFAULT_HOURS_AHEAD), 1, waterdata::MAX_HOURS);

  ui::begin(name, back, ahead, onWindowChanged);
  ui::showStatus("Verbinden met wifi...");

  WiFi.mode(WIFI_STA);
  WiFi.setAutoReconnect(true);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  configTzTime(TZ_INFO, NTP_SERVER_1, NTP_SERVER_2);

  xTaskCreatePinnedToCore(fetchTask, "fetch", 16 * 1024, nullptr, 1, nullptr, 0);
}

void loop() {
  xSemaphoreTake(lock, portMAX_DELAY);
  bool haveData = fetchedNew;
  bool haveStatus = statusNew;
  static waterdata::Data local;
  char status[sizeof(statusText)];
  bool isError = statusIsError;
  if (haveData) {
    local = fetched;
    fetchedNew = false;
  }
  if (haveStatus) {
    strlcpy(status, statusText, sizeof(status));
    statusNew = false;
  }
  xSemaphoreGive(lock);

  if (haveStatus) ui::showStatus(status, isError);
  if (haveData) ui::showData(local);  // na de status, zodat "gemeten om" zichtbaar blijft

  lv_timer_handler();
  delay(5);
}
