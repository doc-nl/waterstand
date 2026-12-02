// Tests op de pc: tijd parsen, raster vullen, meetpunt kiezen, JSON verwerken
// en een schermafdruk van de UI maken met echte gegevens van Rijkswaterstaat.
#include <lvgl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <fstream>
#include <sstream>
#include <string>

#include "rws_parse.h"
#include "ui.h"
#include "waterdata.h"

using namespace waterdata;

static int failures = 0;
#define CHECK(cond)                                                    \
  do {                                                                 \
    if (!(cond)) {                                                     \
      fprintf(stderr, "MISLUKT %s:%d: %s\n", __FILE__, __LINE__, #cond); \
      ++failures;                                                      \
    }                                                                  \
  } while (0)

static std::string readFile(const std::string &path) {
  std::ifstream f(path);
  std::stringstream ss;
  ss << f.rdbuf();
  return ss.str();
}

static void testTime() {
  time_t t;
  CHECK(parseIsoTime("2026-12-02T12:40:00.000+01:00", t));
  CHECK(t == 1796211600);  // 2026-12-02 11:40:00 UTC
  CHECK(parseIsoTime("2026-12-02T11:40:00Z", t) && t == 1796211600);
  CHECK(parseIsoTime("2026-07-01T14:00:00.000+02:00", t) && t == 1782907200);
  CHECK(!parseIsoTime("2026-12-02 12:40", t));
  CHECK(!parseIsoTime("", t));
  char buf[40];
  formatIsoTime(1796211600, buf, sizeof(buf));
  CHECK(strcmp(buf, "2026-12-02T11:40:00.000+00:00") == 0);
}

static void testGrid() {
  Data d;
  d.reset(1796211600 + 125);  // 11:42:05 UTC
  CHECK(d.gridStart == 1796211600 - NOW_SLOT * SLOT_SECONDS);
  CHECK(d.put(METING, 1796211600, 12.4));
  CHECK(d.values[METING][NOW_SLOT] == 12);
  CHECK(d.lastMeasurement == 12);
  CHECK(!d.put(METING, 1796211600, 999999999));  // ontbrekende waarde
  CHECK(!d.put(VERWACHTING, d.gridStart - 600, 1));
  CHECK(!d.put(VERWACHTING, d.gridStart + GRID_SLOTS * 600, 1));
  CHECK(d.put(VERWACHTING, d.gridStart + (GRID_SLOTS - 1) * 600, -3));
}

static void testStations() {
  double km;
  const Station *s = nearestStation(51.98, 4.12, &km);
  CHECK(s && strcmp(s->code, "hoekvanholland") == 0 && km < 1);
  s = nearestStation(53.16, 5.41, &km);  // Harlingen
  CHECK(s && strcmp(s->code, "harlingen.waddenzee") == 0);
  s = nearestStation(51.44, 3.58, &km);  // Vlissingen
  CHECK(s && strcmp(s->code, "vlissingen") == 0);
  CHECK(findStation("scheveningen") != nullptr);
  CHECK(findStation("bestaatniet") == nullptr);
  CHECK(findStation("") == nullptr);
}

static Data loadFixture(const std::string &dir, time_t now) {
  Data d;
  d.reset(now);
  const char *names[SERIES_COUNT] = {"meting", "verwachting", "astronomisch"};
  for (int s = 0; s < SERIES_COUNT; ++s) {
    std::string json = readFile(dir + "/hoekvanholland_" + names[s] + ".json");
    JsonDocument filter;
    rws::buildFilter(filter);
    JsonDocument doc;
    DeserializationError err = deserializeJson(doc, json, DeserializationOption::Filter(filter));
    CHECK(!err);
    int n = rws::storeMeasurements(doc, (Series)s, d);
    printf("  %-13s %3d waarden\n", names[s], n);
    CHECK(n > 60);
  }
  d.valid = true;
  return d;
}

// ---- Schermafdruk ---------------------------------------------------------------
static uint16_t fb[480 * 480];
static void flush(lv_disp_drv_t *drv, const lv_area_t *a, lv_color_t *px) {
  for (int y = a->y1; y <= a->y2; ++y)
    for (int x = a->x1; x <= a->x2; ++x) fb[y * 480 + x] = (px++)->full;
  lv_disp_flush_ready(drv);
}

static void savePpm(const char *path) {
  FILE *f = fopen(path, "wb");
  fprintf(f, "P6\n480 480\n255\n");
  for (int i = 0; i < 480 * 480; ++i) {
    uint16_t c = fb[i];
    unsigned char rgb[3] = {(unsigned char)(((c >> 11) & 0x1F) * 255 / 31),
                            (unsigned char)(((c >> 5) & 0x3F) * 255 / 63),
                            (unsigned char)((c & 0x1F) * 255 / 31)};
    fwrite(rgb, 1, 3, f);
  }
  fclose(f);
}

static void render() {
  for (int i = 0; i < 20; ++i) {
    usleep(40000);
    lv_timer_handler();
  }
}

int main(int argc, char **argv) {
  std::string fixtures = argc > 1 ? argv[1] : "../fixtures";
  setenv("TZ", "CET-1CEST,M3.5.0,M10.5.0/3", 1);
  tzset();

  testTime();
  testGrid();
  testStations();

  time_t now;
  parseIsoTime("2026-12-02T14:43:17Z", now);  // moment waarop de fixtures zijn opgehaald
  Data d = loadFixture(fixtures, now);
  CHECK(d.lastMeasurement == -37);
  CHECK(trend(d) == 1);  // water stijgt weer na laagwater

  lv_init();
  static lv_disp_draw_buf_t buf;
  static lv_color_t pixels[480 * 48];
  lv_disp_draw_buf_init(&buf, pixels, nullptr, 480 * 48);
  static lv_disp_drv_t drv;
  lv_disp_drv_init(&drv);
  drv.hor_res = 480;
  drv.ver_res = 480;
  drv.flush_cb = flush;
  drv.draw_buf = &buf;
  lv_disp_drv_register(&drv);

  ui::begin("Dordrecht Oude Maas, Beneden Merwede", 6, 6, nullptr);
  ui::showData(d);
  render();
  savePpm("scherm_6_6.ppm");

  ui::setWindow(12, 3);
  render();
  savePpm("scherm_12_3.ppm");

  ui::setWindow(1, 1);
  render();
  savePpm("scherm_1_1.ppm");

  // Instellingenscherm openen door op de knop onderaan te tikken
  lv_obj_t *scr = lv_scr_act();
  lv_obj_t *btn = lv_obj_get_child(scr, lv_obj_get_child_cnt(scr) - 2);
  lv_event_send(btn, LV_EVENT_CLICKED, nullptr);
  render();
  savePpm("scherm_instellingen.ppm");
  (void)btn;

  if (failures) {
    fprintf(stderr, "%d test(s) mislukt\n", failures);
    return 1;
  }
  printf("Alle tests geslaagd\n");
  return 0;
}
