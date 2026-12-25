// Waterstand ESP32: toont de waterstand van het dichtstbijzijnde
// Rijkswaterstaat-meetpunt op een Waveshare ESP32-S3-Touch-LCD-2.8C (rond),
// ESP32-S3-Touch-LCD-4.3B (breed) of ESP32-C5-Touch-LCD-2.8 (klein). Zie board.h.
//
// SPDX-License-Identifier: GPL-3.0-or-later

#include <Arduino.h>
#include <Preferences.h>
#include <WiFi.h>
#include <esp_heap_caps.h>
#include <lvgl.h>

#include <new>

#include "config.h"  // voor board.h: secrets.h kan SCHERM_DRAAIING zetten
#include "astro.h"
#include "board.h"
#include "extra.h"
#include "getij.h"
#include "grenzen.h"
#include "netwerk.h"
#include "plaatsen.h"
#include "plek.h"
#include "rws.h"
#include "taal.h"
#include "ui.h"
#include "ui_instellen.h"
#include "ui_kalender.h"
#include "versie.h"
#include "waterdata.h"

namespace {

// ---- Gedeelde toestand tussen de ophaaltaak en de UI-lus -------------------------
SemaphoreHandle_t lock;
waterdata::Data fetched;  // laatste resultaat van de ophaaltaak
bool fetchedNew = false;
waterdata::Extra fetchedExtra;  // laatste wind, temperatuur en afvoer
bool extraNew = false;
uint8_t extraParts = waterdata::EXTRA_ALL;  // wat er aanstaat: wind, temperatuur, afvoer
// In PSRAM (gemaakt in setup): samen te groot voor het interne geheugen, dat TLS nodig heeft
getij::Period *fetchedTide;  // getij van de komende weken bij het meetpunt (springtij, kalender)
bool tideNew = false;
int askedPage = 0;           // andere bladzijde van de getijkalender gevraagd (0 = niets)
getij::Period *fetchedPage;
getij::Period *workTide, *workPage;  // alleen van de ophaaltaak
bool pageNew = false;
char statusText[96] = "";
ui::Status statusKind = ui::Status::Info;
bool statusNew = false;

void setStatus(const char *text, ui::Status kind = ui::Status::Info) {
  xSemaphoreTake(lock, portMAX_DELAY);
  strlcpy(statusText, text, sizeof(statusText));
  statusKind = kind;
  statusNew = true;
  xSemaphoreGive(lock);
  Serial.printf("[status] %s\n", text);
}

// Meetpunt; wordt door de UI-lus gewijzigd en door de ophaaltaak gelezen (onder lock).
const char *stationCode = nullptr;
uint32_t stationGeneration = 0;  // telt op bij elke wissel, zodat oude resultaten vervallen
TaskHandle_t fetchHandle = nullptr;
Preferences prefs;

// Jouw plek: op het scherm gekozen (bewaard), anders LOCATION_LAT/LON uit secrets.h.
// Zonder een van beide een voorlopige plek (Hoek van Holland) tot je er een kiest.
#ifdef LOCATION_LAT
constexpr bool PLACE_IN_CODE = true;
double homeLat = LOCATION_LAT, homeLon = LOCATION_LON;
#else
constexpr bool PLACE_IN_CODE = false;
double homeLat = 51.98, homeLon = 4.12;
#endif

struct StationChoice {
  const char *code;
  const char *name;
  double km;
  bool fixed;
};

bool allStations = false;  // automatisch mag ook een meetpunt met alleen een meting kiezen

// code: gekozen meetpunt, "" = automatisch (dichtstbijzijnde).
StationChoice resolveStation(const char *code) {
  StationChoice r{nullptr, nullptr, 0, *code != 0};
  if (const Station *st = waterdata::findStation(code)) {
    r.code = st->code;
    r.name = st->naam;
    r.km = waterdata::distanceKm(homeLat, homeLon, *st);
  } else if (*code) {
    r.code = r.name = code;  // code staat niet in de lijst; toch proberen
  } else {
    const Station *st = waterdata::nearestStation(homeLat, homeLon, &r.km, allStations);
    r.code = st->code;
    r.name = st->naam;
  }
  return r;
}

// ---- LVGL-koppeling ----------------------------------------------------------------
lv_disp_draw_buf_t drawBuf;
lv_disp_drv_t dispDrv;
lv_indev_drv_t indevDrv;

bool dimmed_();
int swLevel = 100;  // helderheid in software (boards zonder dimbare verlichting)

void flushCb(lv_disp_drv_t *drv, const lv_area_t *area, lv_color_t *pixels) {
  uint32_t n = (uint32_t)(area->x2 - area->x1 + 1) * (area->y2 - area->y1 + 1);
  if (dimmed_()) ui::nightColors(pixels, n);
  if (swLevel < 100) ui::dimColors(pixels, n, swLevel);
  board::drawBitmap(area->x1, area->y1, area->x2, area->y2, pixels);
  lv_disp_flush_ready(drv);
}

// ---- Helderheid en nachtmodus ------------------------------------------------------
int brightness = BACKLIGHT_PERCENT;
int nightMode = ui::NIGHT_OFF;
bool dimmed = false;  // scherm staat nu op nachtstand (rood en gedimd)
uint32_t lastTouchMs = 0;

// Zonsopgang en -ondergang van vandaag op de ingestelde locatie, eens per dag berekend.
// Werkt ook de tijden in de instellingen bij ("16:31 tot 8:39").
astro::RiseSet sunToday;
int sunYday = -1;
void updateSun(time_t now) {
  struct tm tmv;
  localtime_r(&now, &tmv);
  if (tmv.tm_yday == sunYday) return;
  sunYday = tmv.tm_yday;
  sunToday = astro::sun(now, homeLat, homeLon);
  astro::RiseSet tomorrow = astro::sun(now + 24 * 3600, homeLat, homeLon);
  char set[8] = "?", rise[8] = "?", buf[64];
  if (sunToday.set) strftime(set, sizeof(set), "%H:%M", localtime_r(&sunToday.set, &tmv));
  if (tomorrow.rise) strftime(rise, sizeof(rise), "%H:%M", localtime_r(&tomorrow.rise, &tmv));
  snprintf(buf, sizeof(buf), L("%s tot %s"), set, rise);
  ui::setNightInfo(buf);
}

bool isNight() {
  time_t now = time(nullptr);
  if (nightMode == ui::NIGHT_OFF || now < 1700000000) return false;
  if (nightMode == ui::NIGHT_ON) return true;
  updateSun(now);
  if (!sunToday.rise || !sunToday.set) return false;  // geen op- of ondergang (komt hier niet voor)
  return now < sunToday.rise || now >= sunToday.set;
}

bool dimmed_() { return dimmed; }

// Helderheid zetten: met de verlichting, of (zonder dimbare verlichting) door
// de kleuren donkerder te maken en alles opnieuw te tekenen.
void setLight(int percent) {
  board::setBacklight(percent);
  if (board::HW_DIMMING || percent == swLevel) return;
  swLevel = percent;
  lv_obj_invalidate(lv_scr_act());
  lv_obj_invalidate(lv_layer_top());
}

void updateBacklight() {
  bool dim = isNight() && millis() - lastTouchMs > NIGHT_WAKE_SECONDS * 1000UL;
  if (dim != dimmed) {
    dimmed = dim;
    setLight(dim ? NIGHT_BRIGHTNESS : brightness);
    lv_obj_invalidate(lv_scr_act());  // alles opnieuw tekenen in de nieuwe kleuren
    lv_obj_invalidate(lv_layer_top());
  }
}

void touchCb(lv_indev_drv_t *, lv_indev_data_t *data) {
  uint16_t xs[2] = {0, 0}, ys[2] = {0, 0};
  int n = board::readTouches(xs, ys, 2);
  int16_t sx[2] = {(int16_t)xs[0], (int16_t)xs[1]}, sy[2] = {(int16_t)ys[0], (int16_t)ys[1]};
  for (int i = 0; i < n && i < 2; ++i) {
    // Gedraaid scherm (C5): de UI krijgt dezelfde coördinaten als LVGL na zijn draaiing
    int rot = board::LCD_ROTATION;
    if (rot == 2 || rot == 3) {
      sx[i] = board::LCD_WIDTH - sx[i] - 1;
      sy[i] = board::LCD_HEIGHT - sy[i] - 1;
    }
    if (rot == 1 || rot == 3) {
      int16_t t = sy[i];
      sy[i] = sx[i];
      sx[i] = board::LCD_HEIGHT - t - 1;
    }
  }
  ui::touch(n, sx, sy);  // slepen, knijpen en vegen; LVGL krijgt de eerste vinger
  bool pressed = n > 0;
  uint16_t x = xs[0], y = ys[0];
  if (pressed) {
    lastTouchMs = millis();
    if (dimmed) updateBacklight();  // tik: even de gewone kleuren
  }
  if (pressed) {
    data->point.x = x;
    data->point.y = y;
    data->state = LV_INDEV_STATE_PR;
  } else {
    data->state = LV_INDEV_STATE_REL;
  }
}

void lvglBegin() {
  lv_init();
  const size_t lines = 48 * 480 / board::LCD_WIDTH;  // ongeveer 45 kB, ook op het brede scherm
  const size_t bytes = board::LCD_WIDTH * lines * sizeof(lv_color_t);
#ifdef BOARD_WAVESHARE_C5_2_8
  // De C5 heeft weinig intern RAM, en wifi en de TLS-versleuteling (mbedTLS) mogen
  // daar alleen intern geheugen gebruiken. Daarom staat de tekenbuffer hier in PSRAM.
  void *buf = heap_caps_malloc(bytes, MALLOC_CAP_SPIRAM);
  if (!buf) buf = heap_caps_malloc(bytes, MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
#else
  void *buf = heap_caps_malloc(bytes, MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
  if (!buf) buf = heap_caps_malloc(bytes, MALLOC_CAP_SPIRAM);
#endif
  lv_disp_draw_buf_init(&drawBuf, buf, nullptr, board::LCD_WIDTH * lines);

  lv_disp_drv_init(&dispDrv);
  dispDrv.hor_res = board::LCD_WIDTH;
  dispDrv.ver_res = board::LCD_HEIGHT;
  dispDrv.flush_cb = flushCb;
  dispDrv.draw_buf = &drawBuf;
  if (board::LCD_ROTATION) {
    // Draaien in software; LVGL draait de touch-coordinaten mee.
    dispDrv.sw_rotate = 1;
    dispDrv.rotated = (lv_disp_rot_t)board::LCD_ROTATION;
  }
  lv_disp_drv_register(&dispDrv);

  lv_indev_drv_init(&indevDrv);
  indevDrv.type = LV_INDEV_TYPE_POINTER;
  indevDrv.read_cb = touchCb;
  lv_indev_drv_register(&indevDrv);
}

// ---- Instellingen bewaren ------------------------------------------------------------
void onWindowChanged(int back, int ahead) {
  prefs.putUChar("terug2", back);
  prefs.putUChar("vooruit2", ahead);
}

char chosenCode[48];  // blijft geldig zolang stationCode ernaar kan wijzen
void sendRwsLevels(const char *code);

void onStationChanged(const char *code) {
  prefs.putString("meetpunt", code);
  strlcpy(chosenCode, code, sizeof(chosenCode));
  StationChoice st = resolveStation(chosenCode);
  Serial.printf("[meetpunt] gekozen: %s (%.1f km)\n", st.name, st.km);
  xSemaphoreTake(lock, portMAX_DELAY);
  stationCode = st.code;
  ++stationGeneration;
  fetchedNew = false;
  xSemaphoreGive(lock);
  ui::setStation(st.name, st.km, st.fixed);
  sendRwsLevels(st.code);
  if (fetchHandle) xTaskNotifyGive(fetchHandle);  // meteen ophalen
}

// Andere plaats gekozen: het dichtstbijzijnde meetpunt daarbij, en zon en maan van daar.
void onPlaceChanged(const char *name, double lat, double lon) {
  prefs.putString("plaats", name);
  prefs.putDouble("lat", lat);
  prefs.putDouble("lon", lon);
  homeLat = lat;
  homeLon = lon;
  sunYday = -1;
  ui::setHome(homeLat, homeLon, "");
  onStationChanged("");
}

// Plek bepalen: loop() zoekt de netwerken, de ophaaltaak vraagt het aan beaconDB en loop()
// geeft de uitkomst aan het scherm. Alles onder lock.
String nearbyNetworks;  // staat klaar voor de ophaaltaak
bool locateDone = false;
plek::Result locateResult;
double locatedLat = 0, locatedLon = 0;

void onNearbyNetworks(const String &networks) {
  if (!networks.length()) {
    ui::setLocateResult(nullptr, 0, 0, true);
    return;
  }
  xSemaphoreTake(lock, portMAX_DELAY);
  nearbyNetworks = networks;
  locateDone = false;
  xSemaphoreGive(lock);
  if (fetchHandle) xTaskNotifyGive(fetchHandle);
}

void onLocate() { netwerk::scanNearby(onNearbyNetworks); }

// In de ophaaltaak: een klaarstaande vraag afhandelen.
void locateIfAsked() {
  xSemaphoreTake(lock, portMAX_DELAY);
  String networks = nearbyNetworks;
  nearbyNetworks = String();
  xSemaphoreGive(lock);
  if (!networks.length()) return;
  double lat = 0, lon = 0;
  plek::Result result = plek::locate(networks, lat, lon);
  xSemaphoreTake(lock, portMAX_DELAY);
  locateResult = result;
  locatedLat = lat;
  locatedLon = lon;
  locateDone = true;
  xSemaphoreGive(lock);
}

void onNightModeChanged(int mode) {
  nightMode = mode;
  prefs.putUChar("nachtmodus", mode);
}

void onAllStationsChanged(bool on) {
  allStations = on;
  prefs.putBool("alle", on);
  if (!chosenCode[0]) onStationChanged("");  // automatisch: opnieuw kiezen
}

void onWarnLevelChanged(int mode) { prefs.putShort("alarm", mode); }

void onExtraChanged(int parts) {
  extraParts = parts;
  prefs.putUChar("extras", parts);
  if (fetchHandle) xTaskNotifyGive(fetchHandle);  // meteen ophalen (of wissen)
}

void onAlatChanged(bool on) { prefs.putBool("alat", on); }

// Andere taal: opnieuw starten, dan staan alle teksten goed.
void onLanguageChanged(int language) {
  prefs.putUChar("taal", language);
  ESP.restart();
}

// Bladzijde van de getijkalender gevraagd: de ophaaltaak haalt hem op.
void onCalendarPage(int page) {
  xSemaphoreTake(lock, portMAX_DELAY);
  askedPage = page;
  pageNew = false;
  xSemaphoreGive(lock);
  if (fetchHandle) xTaskNotifyGive(fetchHandle);
}

// In de ophaaltaak: een gevraagde bladzijde van de getijkalender ophalen.
void calendarIfAsked() {
  getij::Period &period = *workPage;
  xSemaphoreTake(lock, portMAX_DELAY);
  int page = askedPage;
  askedPage = 0;
  const char *code = stationCode;
  xSemaphoreGive(lock);
  if (!page) return;
  rws::fetchExtremes(code, time(nullptr), page, period);
  xSemaphoreTake(lock, portMAX_DELAY);
  *fetchedPage = period;
  pageNew = true;
  xSemaphoreGive(lock);
}

// In de ophaaltaak: het getij vanaf vandaag, bij een ander meetpunt of een nieuwe dag. Daaruit
// komen springtij en doodtij en de eerste bladzijde van de getijkalender.
void updateTide(const char *code, uint32_t generation) {
  getij::Period &period = *workTide;
  static time_t retryAt = 0;
  static uint32_t sentFor = UINT32_MAX;  // bij welke keuze het scherm dit getij al heeft
  time_t now = time(nullptr);
  const bool same = strcmp(period.code, code) == 0;
  const bool known = same && ((period.valid && period.dayStart[getij::MARGIN] == getij::midnight(now, 0)) ||
                              (period.failed && now < retryAt));
  // Opnieuw gekozen meetpunt: het scherm is gewist, dus nog een keer doorgeven
  if (known && sentFor == generation) return;
  if (!known) {
    rws::fetchExtremes(code, now, 0, period);
    if (period.failed) retryAt = now + 15 * 60;
  }
  xSemaphoreTake(lock, portMAX_DELAY);
  if (generation == stationGeneration) {
    *fetchedTide = period;
    tideNew = true;
    sentFor = generation;
  }
  xSemaphoreGive(lock);
}

// Grenswaarden van Rijkswaterstaat voor een meetpunt naar de UI.
void sendRwsLevels(const char *code) {
  ui::setStationCode(code);
  for (int i = 0; i < AANTAL_GRENZEN; ++i) {
    if (strcmp(GRENZEN[i].code, code) == 0) {
      const Grenzen &g = GRENZEN[i];
      int16_t l[4] = {g.lichtVerhoogd, g.verhoogd, g.hoogwater, g.extreem};
      ui::setRwsLevels(l, g.verlaagd);
      return;
    }
  }
  ui::setRwsLevels(nullptr);
}

void onBrightnessChanged(int percent) {
  brightness = percent;
  setLight(percent);
  prefs.putUChar("helderheid", percent);
}

// ---- Ophaaltaak (draait los van de UI zodat het scherm blijft reageren) -----------
void fetchTask(void *) {
  static waterdata::Data data;  // te groot voor de stack van de taak
  for (;;) {
    if (WiFi.status() != WL_CONNECTED) {
      // Na een halve minuut zeggen wat je kunt doen (verhuisd, ander wachtwoord)
      int shownState = -1;
      for (int n = 0; WiFi.status() != WL_CONNECTED; ++n) {
        int state = !netwerk::configured() ? 0 : n < 60 ? 1 : 2;
        if (state != shownState) {
          shownState = state;
          if (state == 1) setStatus(L("Verbinden met wifi..."));
          else setStatus(state == 0 ? L("Kies je wifi bij de instellingen") : L("Geen wifi, zie de instellingen"),
                         ui::Status::Error);
        }
        vTaskDelay(pdMS_TO_TICKS(500));
      }
    }
    if (time(nullptr) < 1700000000) {
      setStatus(L("Tijd ophalen..."));
      while (time(nullptr) < 1700000000) vTaskDelay(pdMS_TO_TICKS(500));
    }

    ulTaskNotifyTake(pdTRUE, 0);  // wat hiervoor gevraagd is wordt nu verwerkt, wat erna komt de volgende ronde

    locateIfAsked();
    calendarIfAsked();

    xSemaphoreTake(lock, portMAX_DELAY);
    const char *code = stationCode;
    uint32_t generation = stationGeneration;
    xSemaphoreGive(lock);

    String error;
    bool ok = rws::refresh(code, time(nullptr), data, error);
    xSemaphoreTake(lock, portMAX_DELAY);
    bool current = generation == stationGeneration;  // niet intussen van meetpunt gewisseld
    if (ok && current) {
      fetched = data;
      fetchedNew = true;
    }
    xSemaphoreGive(lock);
    if (!current) continue;

    // Wind, watertemperatuur en afvoer: hooguit elke 15 minuten, en opnieuw bij een ander
    // meetpunt (de temperatuur komt van een punt in de buurt) of een andere keuze.
    static waterdata::Extra extraData;
    static uint8_t fetchedParts = 0;
    static uint32_t extraSentFor = UINT32_MAX;
    const uint8_t parts = extraParts;
    bool wantExtra = ok && parts;
    time_t now = time(nullptr);
    if (wantExtra && (!extraData.valid || parts != fetchedParts || strcmp(extraData.forCode, code) != 0 ||
                      now - extraData.fetchedAt >= extra::REFRESH_SECONDS)) {
      extra::fetch(code, now, parts, extraData);
      fetchedParts = parts;
      xSemaphoreTake(lock, portMAX_DELAY);
      if (generation == stationGeneration) {
        fetchedExtra = extraData;
        extraNew = true;
        extraSentFor = generation;
      }
      xSemaphoreGive(lock);
    } else if (wantExtra && extraSentFor != generation) {
      // Opnieuw gekozen meetpunt: het scherm is gewist, dus nog een keer doorgeven
      xSemaphoreTake(lock, portMAX_DELAY);
      if (generation == stationGeneration) {
        fetchedExtra = extraData;
        extraNew = true;
        extraSentFor = generation;
      }
      xSemaphoreGive(lock);
    } else if (!wantExtra && ok && extraData.valid) {
      extraData = waterdata::Extra();  // uitgezet: regel weghalen
      xSemaphoreTake(lock, portMAX_DELAY);
      fetchedExtra = extraData;
      extraNew = true;
      xSemaphoreGive(lock);
    }

    if (ok) updateTide(code, generation);

    if (!ok) {
      String msg = String(L("Ophalen mislukt")) + " (" + error + ")";
      setStatus(msg.c_str(), ui::Status::Error);
    }
    // Wachten tot de volgende verversing (na een fout een minuut), of tot er een
    // ander meetpunt gekozen wordt.
    ulTaskNotifyTake(pdTRUE, pdMS_TO_TICKS((ok ? REFRESH_MINUTES * 60 : 60) * 1000UL));
  }
}

}  // namespace

void setup() {
  Serial.begin(115200);
  delay(200);
  Serial.println("\nWaterstand ESP32 " VERSIE);
  Serial.printf("[geheugen] intern vrij %u kB, PSRAM %u kB\n", heap_caps_get_free_size(MALLOC_CAP_INTERNAL) / 1024,
                ESP.getPsramSize() / 1024);
  lock = xSemaphoreCreateMutex();
  for (getij::Period **p : {&fetchedTide, &fetchedPage, &workTide, &workPage})
    *p = new (heap_caps_malloc_prefer(sizeof(getij::Period), 2, MALLOC_CAP_SPIRAM, MALLOC_CAP_8BIT)) getij::Period();

  prefs.begin("waterstand", false);
  // Nieuwe sleutels (dec 2026): oude keuzes, ook van de vroegere tik-zoomstanden, vervallen.
  int back = constrain(prefs.getUChar("terug2", DEFAULT_HOURS_BACK), 1, waterdata::MAX_HOURS);
  int ahead = constrain(prefs.getUChar("vooruit2", DEFAULT_HOURS_AHEAD), 1, waterdata::MAX_HOURS);
  brightness = constrain(prefs.getUChar("helderheid", BACKLIGHT_PERCENT), 10, 100);
  // Vroeger alleen aan/uit (aan = vaste uren); aan wordt nu Auto (zon).
  nightMode = prefs.getUChar("nachtmodus", prefs.getBool("nacht", false) ? ui::NIGHT_AUTO : ui::NIGHT_OFF);
  allStations = prefs.getBool("alle", false);
  int warnMode = prefs.getShort("alarm", -1);  // standaard: grenzen van Rijkswaterstaat
  // Vroeger een schakelaar voor temperatuur en afvoer samen; wind is nieuw en staat dan aan
  extraParts = prefs.getUChar("extras", prefs.getBool("extra", true) ? waterdata::EXTRA_ALL : waterdata::EXTRA_WIND);
  taal::zet(prefs.getUChar("taal", TAAL_STANDAARD));

  if (!board::begin(brightness)) Serial.println("[scherm] initialisatie mislukt");
  lvglBegin();
  setLight(brightness);

  char placeName[64] = "";
  if (prefs.isKey("plaats")) {
    prefs.getString("plaats", placeName, sizeof(placeName));
    homeLat = prefs.getDouble("lat", homeLat);
    homeLon = prefs.getDouble("lon", homeLon);
  } else if (PLACE_IN_CODE) {
    strlcpy(placeName, plaatsen::nearestName(homeLat, homeLon), sizeof(placeName));
  }

  // Meetpunt: keuze op het scherm (bewaard), anders STATION_CODE, anders het dichtstbijzijnde
  if (prefs.isKey("meetpunt")) prefs.getString("meetpunt", chosenCode, sizeof(chosenCode));
  else strlcpy(chosenCode, STATION_CODE, sizeof(chosenCode));
  StationChoice st = resolveStation(chosenCode);
  stationCode = st.code;
  Serial.printf("[meetpunt] %s: %s (%.1f km)\n", st.fixed ? "vast" : "dichtstbijzijnde", st.name, st.km);

  ui::Callbacks callbacks;
  callbacks.windowChanged = onWindowChanged;
  callbacks.brightnessChanged = onBrightnessChanged;
  callbacks.stationChanged = onStationChanged;
  callbacks.nightModeChanged = onNightModeChanged;
  callbacks.allStationsChanged = onAllStationsChanged;
  callbacks.warnLevelChanged = onWarnLevelChanged;
  callbacks.extraChanged = onExtraChanged;
  callbacks.alatChanged = onAlatChanged;
  callbacks.languageChanged = onLanguageChanged;
  callbacks.calendarPage = onCalendarPage;
  ui::begin(st.name, st.km, st.fixed, back, ahead, brightness, callbacks);
  ui::setHome(homeLat, homeLon, chosenCode);
  ui::setNightMode(nightMode);
  ui::setAllStations(allStations);
  ui::setWarnLevel(warnMode);
  ui::setExtraParts(extraParts);
  ui::setAlat(prefs.getBool("alat", false));
  sendRwsLevels(st.code);
  ui::SetupCallbacks setupCallbacks;
  setupCallbacks.scan = netwerk::scan;
  setupCallbacks.connect = netwerk::connect;
  setupCallbacks.closed = netwerk::cancel;
  setupCallbacks.locate = onLocate;
  setupCallbacks.languageChanged = onLanguageChanged;
  setupCallbacks.placeChanged = onPlaceChanged;
  ui::setSetupCallbacks(setupCallbacks);
  ui::setPlaceName(placeName);
  ui::setWifiName(netwerk::begin(prefs));
  if (!netwerk::configured()) ui::openWifiSetup();  // eerste start: eerst wifi, dan je plaats
  else if (!placeName[0]) ui::openPlaceSetup();
  configTzTime(TZ_INFO, NTP_SERVER_1, NTP_SERVER_2);

  xTaskCreatePinnedToCore(fetchTask, "fetch", 16 * 1024, nullptr, 1, &fetchHandle, 0);
}

void loop() {
  xSemaphoreTake(lock, portMAX_DELAY);
  bool haveData = fetchedNew;
  bool haveStatus = statusNew;
  static waterdata::Data local;
  char status[sizeof(statusText)];
  ui::Status kind = statusKind;
  if (haveData) {
    local = fetched;
    fetchedNew = false;
  }
  if (haveStatus) {
    strlcpy(status, statusText, sizeof(status));
    statusNew = false;
  }
  static waterdata::Extra localExtra;
  bool haveExtra = extraNew;
  if (haveExtra) {
    localExtra = fetchedExtra;
    extraNew = false;
  }
  // De UI maakt zelf een kopie of tekent meteen; dat mag onder het slot, want deze functies
  // roepen geen callbacks aan.
  if (tideNew) ui::showTide(*fetchedTide);
  if (pageNew) ui::showCalendarPage(*fetchedPage);
  tideNew = pageNew = false;
  xSemaphoreGive(lock);
  if (haveExtra) ui::showExtra(localExtra);
  netwerk::poll();

  xSemaphoreTake(lock, portMAX_DELAY);
  bool located = locateDone;
  plek::Result result = locateResult;
  double lat = locatedLat, lon = locatedLon;
  locateDone = false;
  xSemaphoreGive(lock);
  if (located)
    ui::setLocateResult(result == plek::Result::Ok ? plaatsen::nearestName(lat, lon) : nullptr, lat, lon,
                        result == plek::Result::NotFound);

  if (haveStatus) ui::showStatus(status, kind);
  if (haveData) ui::showData(local);  // na de status, zodat de meettijd zichtbaar blijft

  static uint32_t lastTick = 0;
  if (millis() - lastTick >= 1000) {  // leeftijd van de gegevens en de maan bijwerken
    lastTick = millis();
    time_t now = time(nullptr);
    if (now > 1700000000) ui::tick(now);
    updateBacklight();
  }

  lv_timer_handler();
  delay(5);
}
