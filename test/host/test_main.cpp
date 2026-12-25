#include <cctype>
#include <functional>
// Tests op de pc: tijd parsen, raster vullen, meetpunt kiezen, JSON verwerken
// en een schermafdruk van de UI maken met echte gegevens van Rijkswaterstaat.
#include <lvgl.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <fstream>
#include <sstream>
#include <string>

#include "rws_parse.h"
#include "astro.h"
#include "getij_voorbeeld.h"
#include "taal.h"
#include "ui.h"
#include "ui_instellen.h"
#include "ui_kalender.h"
#include "waterdata.h"

using namespace waterdata;

int runLogicTests();  // test_logic.cpp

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
  const Station *dd = findStation("dordrecht.oudemaas.benedenmerwede");
  if (dd) CHECK(distanceKm(51.8133, 4.6901, *dd) < 5);
  s = nearestStation(51.8133, 4.6901, &km);  // Dordrecht
  CHECK(s && strcmp(s->code, "dordrecht.oudemaas.benedenmerwede") == 0);
  // Nijkerk: Nuldernauw heeft alleen een meting, Nijkerkernauw ook een verwachting
  const Station *nul = findStation("nijkerk.nuldernauw");
  CHECK(nul && !nul->full());
  s = nearestStation(52.2629, 5.4754, &km);
  CHECK(s && strcmp(s->code, "nijkerk.nijkerkernauw") == 0);
  // Ver van een volledig meetpunt: het kale meetpunt zelf (minstens 5 km dichterbij)
  const Station *aadorp = findStation("aadorp");
  CHECK(aadorp && !aadorp->full());
  s = nearestStation(aadorp->lat, aadorp->lon, &km);  // standaard: alleen volledige meetpunten
  CHECK(s && s->full() && km > 5);
  s = nearestStation(aadorp->lat, aadorp->lon, &km, true);  // "Alle meetpunten" aan
  CHECK(s == aadorp && km < 0.1);
  CHECK(AANTAL_STATIONS > 300);
  // Buur met astronomisch getij voor IJmuiden, noordersluis, west
  const Station *ijm = findStation("ijmuiden.noordersluis.west");
  const Station *buur = ijm ? nearestWith(*ijm, ST_ASTRONOMISCH, 15) : nullptr;
  CHECK(buur && (buur->flags & ST_ASTRONOMISCH) && distanceKm(ijm->lat, ijm->lon, *buur) < 15);
  if (buur) printf("  astro voor IJmuiden noordersluis west: %s\n", buur->naam);
}

static void fmtLocal(time_t t, char *buf, size_t len) {
  struct tm tmv;
  localtime_r(&t, &tmv);
  strftime(buf, len, "%H:%M", &tmv);
}

static void testTides(const Data &d, time_t now) {
  TideInfo ti = nextTides(d, now);
  char hw[8] = "", lw[8] = "", lw2[8] = "";
  fmtLocal(ti.hw.time, hw, sizeof(hw));
  fmtLocal(ti.lw.time, lw, sizeof(lw));
  fmtLocal(ti.lw2.time, lw2, sizeof(lw2));
  printf("  HW %s %+d  LW %s %+d  agger %d (%s %+d)\n", hw, ti.hw.value, lw, ti.lw.value, ti.agger, lw2,
         ti.lw2.value);
  CHECK(ti.hw.valid && strcmp(hw, "21:10") == 0 && ti.hw.value == 141);
  CHECK(ti.lw.valid && strcmp(lw, "16:50") == 0 && ti.lw.value == -50);
  CHECK(ti.agger && ti.lw2.valid && strcmp(lw2, "14:30") == 0);

  // Zonder gegevens: niets geldig
  Data empty;
  empty.reset(now);
  TideInfo none = nextTides(empty, now);
  CHECK(!none.hw.valid && !none.lw.valid && !none.agger);
}

static Data loadFixture(const std::string &dir, const char *station, time_t now);

// Rivier: lang dalen, kort stijgen, laagwater met een vlakke bodem (2 december 2026).
static void testDordrecht(const std::string &fixtures) {
  time_t now;
  parseIsoTime("2026-12-02T15:24:04Z", now);
  Data d = loadFixture(fixtures, "dordrecht", now);
  TideInfo ti = nextTides(d, now);
  char hw[8] = "", lw[8] = "";
  fmtLocal(ti.hw.time, hw, sizeof(hw));
  fmtLocal(ti.lw.time, lw, sizeof(lw));
  printf("  Dordrecht: HW %s %+d  LW %s %+d  agger %d\n", hw, ti.hw.value, lw, ti.lw.value, ti.agger);
  // Volgens Rijkswaterstaat: laagwater rond 19:07 (verwachting 19 cm), hoogwater rond 23:12.
  CHECK(ti.lw.valid && strcmp(lw, "19:10") == 0 && ti.lw.value == 19);
  CHECK(ti.hw.valid && strcmp(hw, "23:10") == 0 && ti.hw.value == 92);
  CHECK(!ti.agger);
}

// Kunstmatige getijcurve: twee gelijke toppen met een dipje ertussen, en een
// tweede top die hoger is dan de eerste binnen hetzelfde hoogwater.
static void testPlateaus() {
  Data d;
  d.reset(1796211600);
  time_t t0 = d.gridStart + (time_t)NOW_SLOT * SLOT_SECONDS;
  for (int i = NOW_SLOT; i < GRID_SLOTS; ++i) {
    double h = (i - NOW_SLOT) / 6.0;  // uren na nu
    double v = 100 * cos(2 * M_PI * (h - 6) / 12.4);
    d.put(VERWACHTING, t0 + (time_t)(i - NOW_SLOT) * SLOT_SECONDS, v);
  }
  for (int i = 0; i < NOW_SLOT; ++i) d.put(VERWACHTING, d.gridStart + (time_t)i * SLOT_SECONDS, 100 * cos(2 * M_PI * ((i - NOW_SLOT) / 6.0 - 6) / 12.4));
  // Top rond 6 uur na nu vervangen door: 90 90 90 88 90 90 90 en later een top van 95.
  int top = NOW_SLOT + 6 * SLOTS_PER_HOUR;
  int16_t *v = d.values[VERWACHTING];
  for (int j = top - 6; j <= top + 6; ++j) v[j] = 80;
  v[top - 3] = v[top - 2] = v[top - 1] = 90;
  v[top] = 88;
  v[top + 1] = v[top + 2] = v[top + 3] = 90;
  TideInfo ti = nextTides(d, t0);
  CHECK(ti.hw.valid && ti.hw.value == 90);
  // Tweede, hogere top 2,5 uur later (binnen hetzelfde hoogwater): die moet winnen.
  int top2 = top + 15;
  for (int j = top + 4; j < top2 + 4; ++j) v[j] = 82;
  v[top2 - 1] = 94;
  v[top2] = 95;
  v[top2 + 1] = 94;
  ti = nextTides(d, t0);
  CHECK(ti.hw.valid && ti.hw.value == 95 && ti.hw.time == d.gridStart + (time_t)top2 * SLOT_SECONDS);
}

static void testAstro() {
  time_t t;
  parseIsoTime("2026-12-02T15:30:00Z", t);
  char b[8];
  astro::RiseSet sun = astro::sun(t, 51.8133, 4.6901), mn = astro::moon(t, 51.8133, 4.6901);
  // Ter vergelijking (getij-app, Dordrecht): zon 08:27-16:35, maan 01:04-13:32.
  fmtLocal(sun.rise, b, sizeof(b));
  CHECK(strcmp(b, "08:27") == 0 || strcmp(b, "08:26") == 0 || strcmp(b, "08:28") == 0);
  fmtLocal(sun.set, b, sizeof(b));
  CHECK(strncmp(b, "16:3", 4) == 0);
  fmtLocal(mn.rise, b, sizeof(b));
  CHECK(strncmp(b, "01:0", 4) == 0);
  fmtLocal(mn.set, b, sizeof(b));
  CHECK(strncmp(b, "13:3", 4) == 0);
  CHECK(strcmp(astro::phaseName(moonPhase(t)), "Laatste kwartier") == 0);
  CHECK(springNeap(t) == -1);  // doodtij
}

static void testMoon() {
  time_t now;
  parseIsoTime("2026-12-02T15:27:00Z", now);  // 35,5% volgens de maankalender
  double ill = moonIllumination(moonPhase(now));
  printf("  maan %.1f%%\n", ill * 100);
  CHECK(ill > 0.345 && ill < 0.365);
  CHECK(moonPhase(now) > 0.5);  // afnemend
  time_t t;
  parseIsoTime("2026-12-24T01:28:00Z", t);  // volle maan
  double p = moonPhase(t);
  CHECK(p > 0.47 && p < 0.53);
  CHECK(moonIllumination(p) > 0.98);
  parseIsoTime("2026-12-09T00:52:00Z", t);  // nieuwe maan
  p = moonPhase(t);
  CHECK(p < 0.03 || p > 0.97);
  CHECK(moonIllumination(p) < 0.02);
}

// Zoekt de knop met een label dat begint met `prefix`.
static lv_obj_t *findButton(lv_obj_t *parent, const char *prefix) {
  for (uint32_t i = 0; i < lv_obj_get_child_cnt(parent); ++i) {
    lv_obj_t *o = lv_obj_get_child(parent, i);
    if (lv_obj_check_type(o, &lv_label_class) && strncmp(lv_label_get_text(o), prefix, strlen(prefix)) == 0)
      return parent;
    if (lv_obj_t *f = findButton(o, prefix)) return f;
  }
  return nullptr;
}

// Het sluitkruisje (Klaar/Terug in vroegere versies): de klikbare knop die niet meeschuift.
static lv_obj_t *findClose(lv_obj_t *parent) {
  for (uint32_t i = 0; i < lv_obj_get_child_cnt(parent); ++i) {
    lv_obj_t *o = lv_obj_get_child(parent, i);
    if (lv_obj_has_flag(o, LV_OBJ_FLAG_FLOATING) && lv_obj_has_flag(o, LV_OBJ_FLAG_CLICKABLE)) return o;
    if (lv_obj_t *f = findClose(o)) return f;
  }
  return nullptr;
}

// Label dat `part` ergens in de tekst heeft
static lv_obj_t *findText(lv_obj_t *parent, const char *part) {
  for (uint32_t i = 0; i < lv_obj_get_child_cnt(parent); ++i) {
    lv_obj_t *o = lv_obj_get_child(parent, i);
    if (lv_obj_check_type(o, &lv_label_class) && strstr(lv_label_get_text(o), part)) return o;
    if (lv_obj_t *f = findText(o, part)) return f;
  }
  return nullptr;
}

static char pickedCode[48] = "-";
static void onPicked(const char *code) { strlcpy(pickedCode, code, sizeof(pickedCode)); }

static lv_obj_t *findType(lv_obj_t *parent, const lv_obj_class_t *cls) {
  for (uint32_t i = 0; i < lv_obj_get_child_cnt(parent); ++i) {
    lv_obj_t *o = lv_obj_get_child(parent, i);
    if (lv_obj_check_type(o, cls)) return o;
  }
  return nullptr;
}

// Randgevallen van tijd: negatieve tijdzone, schrikkeldag, ongeldige waarden.
static void testTimeEdges() {
  time_t t;
  CHECK(parseIsoTime("2026-12-02T06:40:00-05:00", t) && t == 1796211600);
  CHECK(parseIsoTime("2028-02-29T00:00:00Z", t) && t == 1835395200);
  CHECK(parseIsoTime("2026-12-02T11:40:00.123456Z", t) && t == 1796211600);
  CHECK(!parseIsoTime("2026-13-02T11:40:00Z", t));  // maand 13
  CHECK(!parseIsoTime("2026-12-00T11:40:00Z", t));  // dag 0
  CHECK(!parseIsoTime("2026-12-02T24:00:00Z", t));  // uur 24
  CHECK(!parseIsoTime("2026-12-02T11:40:00", t));   // geen tijdzone
  CHECK(!parseIsoTime("2026-12-02T11:40:00+1", t)); // onvolledige tijdzone
  CHECK(!parseIsoTime("abcd-12-02T11:40:00Z", t));
  CHECK(!parseIsoTime(nullptr, t));
  // Heen en terug
  char buf[40];
  formatIsoTime(1835395200, buf, sizeof(buf));
  CHECK(parseIsoTime(buf, t) && t == 1835395200);
}

// Data met een meting op "nu" en een verwachting die stijgt tot +150 en daalt tot -80.
static Data limitData(time_t now) {
  Data d;
  d.reset(now);
  for (int s = 0; s < SERIES_COUNT; ++s)
    for (int i = 0; i < GRID_SLOTS; ++i) d.values[s][i] = NO_VALUE;
  d.put(METING, d.gridStart + (time_t)(NOW_SLOT - 3) * SLOT_SECONDS, 40);
  d.put(METING, d.gridStart + (time_t)NOW_SLOT * SLOT_SECONDS, 50);
  for (int i = NOW_SLOT; i < GRID_SLOTS; ++i) {
    int k = i - NOW_SLOT;  // 0..288
    int v = k <= 60 ? 50 + k * 100 / 60 : 150 - (k - 60) * 230 / 228;
    d.values[VERWACHTING][i] = (int16_t)v;
  }
  d.valid = true;
  return d;
}

static void testLimits() {
  time_t now = 1796211600;
  Data d = limitData(now);
  Exceedance e = checkLevel(d, 100);
  CHECK(!e.active && e.expected);
  CHECK(e.time == d.gridStart + (time_t)(NOW_SLOT + 30) * SLOT_SECONDS);  // halverwege de stijging
  CHECK(e.peak == 150);
  e = checkLevel(d, 50);  // de meting zit er nu al op
  CHECK(e.active && e.time == d.lastMeasurementTime);
  e = checkLevel(d, 200);
  CHECK(!e.active && !e.expected);
  e = checkBelow(d, -50);
  CHECK(!e.active && e.expected && e.peak == -80);
  e = checkBelow(d, -100);
  CHECK(!e.active && !e.expected);
  d.valid = false;  // ongeldige gegevens geven nooit een waarschuwing
  e = checkLevel(d, 100);
  CHECK(!e.active && !e.expected);
}

static void testTrend() {
  time_t now = 1796211600;
  Data d = limitData(now);
  CHECK(trend(d) == 1);  // +10 cm in 30 minuten
  d.put(METING, now, 30);
  CHECK(trend(d) == -1);
  d.put(METING, now, 41);
  CHECK(trend(d) == 0);  // binnen 2 cm: gelijk
  Data leeg;
  leeg.reset(now);
  for (int i = 0; i < GRID_SLOTS; ++i) leeg.values[METING][i] = NO_VALUE;
  CHECK(trend(leeg) == 0);  // geen meting
}

// Afwijkende of kapotte antwoorden mogen niet crashen en leveren geen waarden.
static void testJsonRobust() {
  const char *bad[] = {
      "{}",
      "{\"WaarnemingenLijst\":null}",
      "{\"WaarnemingenLijst\":[{\"MetingenLijst\":[{\"Tijdstip\":\"nonsens\",\"Meetwaarde\":{\"Waarde_Numeriek\":12}}]}]}",
      "{\"WaarnemingenLijst\":[{\"MetingenLijst\":[{\"Tijdstip\":\"2026-12-02T12:40:00.000+01:00\",\"Meetwaarde\":{}}]}]}",
      "{\"WaarnemingenLijst\":[{\"MetingenLijst\":[{\"Tijdstip\":\"2026-12-02T12:40:00.000+01:00\",\"Meetwaarde\":{\"Waarde_Numeriek\":999999999}}]}]}",
      "{\"WaarnemingenLijst\":[{\"MetingenLijst\":[{\"Tijdstip\":\"1990-01-01T00:00:00Z\",\"Meetwaarde\":{\"Waarde_Numeriek\":1}}]}]}",
      "[1,2,3]",
  };
  for (const char *json : bad) {
    Data d;
    d.reset(1796211600);
    JsonDocument filter;
    rws::buildFilter(filter);
    JsonDocument doc;
    deserializeJson(doc, json, DeserializationOption::Filter(filter));
    CHECK(rws::storeMeasurements(doc, METING, d) == 0);
    CHECK(!d.hasSeries(METING));
  }
  // Een goed antwoord met twee reeksen (WaarnemingenLijst met twee items) telt beide
  const char *ok =
      "{\"WaarnemingenLijst\":[{\"MetingenLijst\":[{\"Tijdstip\":\"2026-12-02T12:40:00.000+01:00\","
      "\"Meetwaarde\":{\"Waarde_Numeriek\":-12.6}}]},{\"MetingenLijst\":[{\"Tijdstip\":"
      "\"2026-12-02T12:50:00.000+01:00\",\"Meetwaarde\":{\"Waarde_Numeriek\":3}}]}]}";
  Data d;
  d.reset(1796211600);
  JsonDocument doc;
  deserializeJson(doc, ok);
  CHECK(rws::storeMeasurements(doc, METING, d) == 2);
  CHECK(d.values[METING][NOW_SLOT] == -13);
  CHECK(d.lastMeasurement == 3);
}

static lv_obj_t *findChart(lv_obj_t *parent) {
  for (uint32_t i = 0; i < lv_obj_get_child_cnt(parent); ++i) {
    lv_obj_t *o = lv_obj_get_child(parent, i);
    if (lv_obj_check_type(o, &lv_chart_class)) return o;
  }
  return nullptr;
}

static Data loadFixture(const std::string &dir, const char *station, time_t now) {
  Data d;
  d.reset(now);
  const char *names[SERIES_COUNT] = {"meting", "verwachting", "astronomisch"};
  for (int s = 0; s < SERIES_COUNT; ++s) {
    std::string json = readFile(dir + "/" + station + "_" + names[s] + ".json");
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
// Schermmaat: 480x480 (rond), met SCHERM=breed 800x480 of met SCHERM=klein 320x240.
static int W = 480, H = 480;
static const char *prefix = "";
static uint16_t fb[800 * 480];
static bool night = false;
static void flush(lv_disp_drv_t *drv, const lv_area_t *a, lv_color_t *px) {
  if (night) ui::nightColors(px, (uint32_t)(a->x2 - a->x1 + 1) * (a->y2 - a->y1 + 1));
  for (int y = a->y1; y <= a->y2; ++y)
    for (int x = a->x1; x <= a->x2; ++x) fb[y * W + x] = (px++)->full;
  lv_disp_flush_ready(drv);
}

static void savePpm(const char *name) {
  char path[128];
  snprintf(path, sizeof(path), "%s%s", prefix, name);
  FILE *f = fopen(path, "wb");
  fprintf(f, "P6\n%d %d\n255\n", W, H);
  for (int i = 0; i < W * H; ++i) {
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

static int askedPage = -1, askedParts = -1, askedLanguage = -1;
static bool askedAlat = false;

static void click(lv_obj_t *o) {
  CHECK(o != nullptr);
  const int16_t at[1] = {5};  // echte tik: een vinger erop en eraf, zonder schuiven
  ui::touch(1, at, at);
  ui::touch(0, nullptr, nullptr);
  if (o) lv_event_send(o, LV_EVENT_CLICKED, nullptr);
  render();
}
static void closeTop() { click(findClose(lv_obj_get_child(lv_scr_act(), -1))); }

// Wind, weergave, ALAT, getijkalender en uitleg; ook in het Engels (TAAL=en).
static void testNewScreens(const Data &d, time_t now) {
  const bool en = taal::huidig() == taal::EN;
  lv_obj_t *scr = lv_obj_create(nullptr);
  lv_scr_load(scr);
  ui::Callbacks cbs;
  cbs.calendarPage = [](int page) { askedPage = page; };
  cbs.extraChanged = [](int parts) { askedParts = parts; };
  cbs.alatChanged = [](bool on) { askedAlat = on; };
  cbs.languageChanged = [](int language) { askedLanguage = language; };
  ui::begin("Hoek van Holland", 1.5, false, 6, 6, 80, cbs);
  ui::setHome(51.8133, 4.6901, "");
  ui::setStationCode("hoekvanholland");
  ui::showData(d);

  Extra x;
  x.valid = true;
  x.fetchedAt = now;
  x.hasTemp = true;
  x.temp = 6.2f;
  x.tempTime = now - 1200;
  x.tempName = "Hoek van Holland";
  x.hasFlow[0] = x.hasFlow[1] = true;
  x.flow[0] = 1110;
  x.flow24[0] = 1290;
  x.flow[1] = 230;
  x.flow24[1] = 228;
  x.wind.valid = true;
  x.wind.now = {now, 7.2f, 13.5f, 225};
  for (int i = 0; i < WIND_AHEAD; ++i) x.wind.ahead[i] = {now + (i + 1) * 10800, 8.0f + i, 13.0f + 2 * i, 240};
  x.wind.aheadCount = WIND_AHEAD;
  x.wind.maxGust = {now + 9 * 3600, 11, 19, 250};
  ui::showExtra(x);
  render();
  savePpm("scherm_wind.ppm");
  CHECK(findText(scr, en ? "SW" : "ZW") != nullptr);

  // Details over wind en water
  lv_obj_t *line = findText(scr, "Bft");
  while (line && !lv_obj_has_flag(line, LV_OBJ_FLAG_CLICKABLE)) line = lv_obj_get_parent(line);
  click(line);
  savePpm("scherm_details.ppm");
  lv_obj_scroll_by(lv_obj_get_child(scr, -1), 0, -H * 2 / 3, LV_ANIM_OFF);
  render();
  savePpm("scherm_details_onder.ppm");
  closeTop();

  // Getijkalender
  static getij::Period p;
  p.begin("hoekvanholland", 1798232400, 0);  // 25 dec 2026
  for (const auto &e : GETIJ_HOEKVANHOLLAND) p.add((time_t)e.time, e.cm);
  p.finish();
  ui::showTide(p);
  render();
  savePpm("scherm_getij.ppm");
  // Klein: tik op HW en LW. Rond en breed: de kalenderknop, en HW en LW doen daar niets.
  lv_obj_t *tides = findText(scr, "HW");
  const bool tap = tides && lv_obj_has_flag(tides, LV_OBJ_FLAG_CLICKABLE);
  CHECK(tap == (W == 320));
  if (!tap) {
    tides = nullptr;
    for (uint32_t i = 0; i < lv_obj_get_child_cnt(scr); ++i) {  // de knop met het getekende blaadje
      lv_obj_t *o = lv_obj_get_child(scr, i);
      if (lv_obj_check_type(o, &lv_btn_class) && !lv_obj_has_flag(o, LV_OBJ_FLAG_HIDDEN) && lv_obj_get_child_cnt(o) == 1 &&
          lv_obj_get_child_cnt(lv_obj_get_child(o, 0)) == 7)
        tides = o;
    }
  }
  click(tides);
  CHECK(ui::calendarVisible());
  savePpm("scherm_kalender.ppm");
  CHECK(findText(scr, en ? "Fri 25 Dec" : "vr 25 dec") != nullptr);
  CHECK(findText(scr, en ? "spring tide" : "springtij") != nullptr && findText(scr, en ? "neap tide" : "doodtij") != nullptr);
  lv_obj_t *next = findButton(lv_obj_get_child(scr, -1), en ? "Next 4 weeks" : "Volgende 4 weken");
  if (next) lv_obj_scroll_to_view(next, LV_ANIM_OFF);
  render();
  savePpm("scherm_kalender_onder.ppm");
  click(next);
  CHECK(askedPage == 1);
  CHECK(findText(scr, en ? "Loading tides" : "Getij ophalen") != nullptr);
  static getij::Period q;
  q.begin("vlissingen", 1798232400, 1);  // ander meetpunt: hoort hier niet
  ui::showCalendarPage(q);
  CHECK(findText(scr, en ? "Loading tides" : "Getij ophalen") != nullptr);
  q.begin("hoekvanholland", 1798232400, 1);
  q.failed = true;
  ui::showCalendarPage(q);
  render();
  CHECK(findText(scr, en ? "Loading failed" : "Ophalen mislukt.") != nullptr);
  q.begin("hoekvanholland", 1798232400, 1);
  for (int i = 0; i < 100; ++i) q.add(1798232400 + 28 * 86400 + i * 22357, i % 2 ? 110 : -60);
  q.finish();
  ui::showCalendarPage(q);
  render();
  savePpm("scherm_kalender_2.ppm");
  CHECK(findText(scr, en ? "Fri 22 Jan" : "vr 22 jan") != nullptr);
  click(findButton(lv_obj_get_child(scr, -1), en ? "Previous 4 weeks" : "Vorige 4 weken"));
  CHECK(findText(scr, en ? "Fri 25 Dec" : "vr 25 dec") != nullptr);
  closeTop();
  CHECK(!ui::calendarVisible());

  // Weergave: schakelaars, ALAT en taal
  lv_obj_t *chart = findChart(scr);
  lv_event_send(chart, LV_EVENT_LONG_PRESSED, nullptr);
  render();
  savePpm("scherm_instellingen_nieuw.ppm");
  lv_obj_t *settings = lv_obj_get_child(scr, -1);
  lv_obj_scroll_to_y(settings, LV_COORD_MAX, LV_ANIM_OFF);
  render();
  savePpm("scherm_instellingen_eind.ppm");
  click(findButton(settings, en ? "Display" : "Weergave"));
  savePpm("scherm_weergave.ppm");
  lv_obj_t *page = lv_obj_get_child(scr, -1);
  CHECK(findText(page, "92 cm") != nullptr);
  lv_obj_t *sw[4] = {};
  int n = 0;
  for (uint32_t i = 0; i < lv_obj_get_child_cnt(page) && n < 4; ++i)
    if (lv_obj_check_type(lv_obj_get_child(page, i), &lv_switch_class)) sw[n++] = lv_obj_get_child(page, i);
  CHECK(n == 4);
  auto toggle = [&](int i) {
    if (lv_obj_has_state(sw[i], LV_STATE_CHECKED)) lv_obj_clear_state(sw[i], LV_STATE_CHECKED);
    else lv_obj_add_state(sw[i], LV_STATE_CHECKED);
    lv_event_send(sw[i], LV_EVENT_VALUE_CHANGED, nullptr);
  };
  if (n == 4) {
    toggle(2);  // rivierafvoer uit
    CHECK(askedParts == (EXTRA_TEMP | EXTRA_WIND));
    toggle(3);
    CHECK(askedAlat);
  }
  lv_obj_scroll_to_y(page, LV_COORD_MAX, LV_ANIM_OFF);
  render();
  savePpm("scherm_weergave_onder.ppm");
  click(findButton(page, en ? "English" : "Nederlands"));
  CHECK(askedLanguage == -1);  // deze taal staat al aan
  click(findButton(page, en ? "Nederlands" : "English"));
  CHECK(askedLanguage == (en ? taal::NL : taal::EN));
  closeTop();
  closeTop();
  render();
  savePpm("scherm_alat.ppm");
  CHECK(findText(scr, "cm ALAT") != nullptr);
  char stand[8];
  snprintf(stand, sizeof(stand), "+%d", -37 + 92);
  CHECK(findText(scr, stand) != nullptr);  // -37 cm NAP
  CHECK(findText(scr, "Rijn") == nullptr && findText(scr, "Rhine") == nullptr);

  // Uitleg, in delen
  lv_event_send(chart, LV_EVENT_LONG_PRESSED, nullptr);
  render();
  click(findButton(lv_obj_get_child(scr, -1), en ? "Help" : "Uitleg"));
  savePpm("scherm_uitleg.ppm");
  lv_obj_scroll_to_y(lv_obj_get_child(scr, -1), LV_COORD_MAX, LV_ANIM_OFF);
  render();
  savePpm("scherm_uitleg_onder.ppm");
  closeTop();
  closeTop();

  // Oude gegevens: de dag en de leeftijd staan erbij
  ui::tick(now + 3 * 86400);
  render();
  savePpm("scherm_oud.ppm");
  CHECK(findText(scr, en ? "days old" : "dagen oud") != nullptr);
  ui::tick(now);
  ui::setAlat(false);

  if (lv_obj_t *moon = findType(scr, &lv_canvas_class)) lv_event_send(moon, LV_EVENT_CLICKED, nullptr);
  render();
  savePpm("scherm_maan_nieuw.ppm");

  // Eerste start: netwerklijst met onderaan de andere taal
  ui::SetupCallbacks sc;
  sc.languageChanged = [](int language) { askedLanguage = language; };
  ui::setSetupCallbacks(sc);
  scr = lv_obj_create(nullptr);
  lv_scr_load(scr);
  ui::begin("Hoek van Holland", 1.5, false, 6, 6, 80, cbs);
  ui::openWifiSetup();
  const ui::WifiNetwork nets[2] = {{"Thuis", -50, false}, {"Buren", -80, false}};
  ui::setWifiNetworks(nets, 2);
  render();
  savePpm("scherm_wifi.ppm");
  askedLanguage = -1;
  click(findButton(scr, en ? "Nederlands" : "English"));
  CHECK(askedLanguage == (en ? taal::NL : taal::EN));
}

int main(int argc, char **argv) {
  std::string fixtures = argc > 1 ? argv[1] : "../fixtures";
  if (const char *m = getenv("SCHERM"); m && strcmp(m, "breed") == 0) {
    W = 800;
    prefix = "breed_";
  } else if (m && strcmp(m, "klein") == 0) {
    W = 320;
    H = 240;
    prefix = "klein_";
  }
  setenv("TZ", "CET-1CEST,M3.5.0,M10.5.0/3", 1);
  tzset();

  const bool english = getenv("TAAL") && strcmp(getenv("TAAL"), "en") == 0;
  if (english) {  // alleen de nieuwe schermen, in het Engels
    static char enPrefix[16];
    snprintf(enPrefix, sizeof(enPrefix), "en_%s", prefix);
    prefix = enPrefix;
  }
  testTime();
  testGrid();
  testStations();
  testMoon();
  testAstro();
  testPlateaus();
  testTimeEdges();
  testLimits();
  testTrend();
  testJsonRobust();
  failures += runLogicTests();

  time_t now;
  parseIsoTime("2026-12-02T14:43:17Z", now);  // moment waarop de fixtures zijn opgehaald
  Data d = loadFixture(fixtures, "hoekvanholland", now);
  CHECK(d.lastMeasurement == -37);
  CHECK(trend(d) == 1);  // water stijgt weer na laagwater
  testTides(d, now);
  testDordrecht(fixtures);

  lv_init();
  static lv_disp_draw_buf_t buf;
  static lv_color_t pixels[800 * 48];
  lv_disp_draw_buf_init(&buf, pixels, nullptr, W * 48);
  static lv_disp_drv_t drv;
  lv_disp_drv_init(&drv);
  drv.hor_res = W;
  drv.ver_res = H;
  drv.flush_cb = flush;
  drv.draw_buf = &buf;
  lv_disp_drv_register(&drv);

  if (english) {
    taal::zet(taal::EN);
    testNewScreens(d, now);
    if (!failures) printf("Alle tests geslaagd (Engels)\n");
    return failures ? 1 : 0;
  }

  ui::Callbacks cbs;
  cbs.stationChanged = onPicked;
  // Zonder gegevens (net opgestart)
  ui::begin("Dordrecht Oude Maas, Beneden Merwede", 1.5, false, 6, 6, 80, cbs);
  ui::showStatus("Verbinden met wifi...");
  render();
  savePpm("scherm_opstarten.ppm");

  lv_obj_t *scr = lv_obj_create(nullptr);
  lv_scr_load(scr);
  ui::begin("Hoek van Holland", 1.5, false, 6, 6, 80, cbs);
  ui::setHome(51.8133, 4.6901, "");  // Dordrecht
  ui::showData(d);
  render();
  savePpm("scherm_6_6.ppm");

  // Korte tik op de grafiek: volgend zoomniveau (12/12)
  lv_obj_t *chart = findChart(scr);
  CHECK(chart != nullptr);
  lv_event_send(chart, LV_EVENT_SHORT_CLICKED, nullptr);
  render();
  savePpm("scherm_12_12.ppm");

  ui::setWindow(3, 3);
  render();
  savePpm("scherm_3_3.ppm");

  usleep(2600000);  // melding over het zoomniveau laten verlopen
  ui::tick(now);
  ui::setWindow(12, 3);
  ui::showStatus("Ophalen mislukt (HTTP 503)", ui::Status::Error);
  render();
  savePpm("scherm_fout.ppm");

  // Lang drukken: instellingen
  ui::setWindow(6, 6);
  lv_event_send(chart, LV_EVENT_LONG_PRESSED, nullptr);
  render();
  savePpm("scherm_instellingen.ppm");

  // Meetpunt kiezen: lijst op afstand, dan een meetpunt aantikken
  lv_obj_t *pill = findButton(scr, "Meetpunt:");
  CHECK(pill != nullptr);
  if (pill) lv_event_send(pill, LV_EVENT_CLICKED, nullptr);
  render();
  savePpm("scherm_meetpunt.ppm");
  lv_obj_t *row = pill ? findButton(lv_obj_get_child(scr, -1), "Dordrecht Oude Maas") : nullptr;
  CHECK(row != nullptr);
  if (row) lv_event_send(row, LV_EVENT_CLICKED, nullptr);
  CHECK(strcmp(pickedCode, "dordrecht.oudemaas.benedenmerwede") == 0);
  ui::setStation("Dordrecht Oude Maas, Beneden Merwede", 1.5, true);
  render();
  savePpm("scherm_instellingen_vast.ppm");

  // Instellingen omlaag geschoven: nachtmodus en waarschuwing
  lv_obj_t *settingsObj = lv_obj_get_parent(pill);
  ui::setNightMode(ui::NIGHT_AUTO);
  ui::setNightInfo("16:31 tot 8:39");
  lv_obj_scroll_to_y(settingsObj, 260, LV_ANIM_OFF);
  render();
  savePpm("scherm_instellingen_onder.ppm");
  lv_obj_scroll_to_y(settingsObj, LV_COORD_MAX, LV_ANIM_OFF);  // helemaal onderaan: bronvermelding
  render();
  savePpm("scherm_instellingen_bron.ppm");
  lv_obj_scroll_to_y(settingsObj, 0, LV_ANIM_OFF);
  lv_obj_t *klaar = findClose(settingsObj);
  if (klaar) lv_event_send(klaar, LV_EVENT_CLICKED, nullptr);

  // Naam van het meetpunt staat stil; tikken laat hem een keer voorbij schuiven
  {
    ui::setStation("Dordrecht Oude Maas, Kop van 't Land en verder", 2.1, true);
    render();
    lv_obj_t *nameBox = findButton(scr, "Dordrecht Oude Maas");
    CHECK(nameBox != nullptr);
    lv_obj_t *nameLbl = nameBox ? lv_obj_get_child(nameBox, 0) : nullptr;
    CHECK(nameLbl && lv_label_get_long_mode(nameLbl) == LV_LABEL_LONG_DOT);
    render();
    CHECK(nameLbl && lv_obj_get_x(nameLbl) == 0);  // schuift niet uit zichzelf
    savePpm("scherm_naam_stil.ppm");
    if (nameBox) lv_event_send(nameBox, LV_EVENT_CLICKED, nullptr);
    render();
    render();
    savePpm("scherm_naam_schuift.ppm");
    CHECK(nameLbl && lv_obj_get_x(nameLbl) < 0);
    for (int i = 0; i < 12; ++i) render();
    CHECK(nameLbl && lv_obj_get_x(nameLbl) == 0 && lv_label_get_long_mode(nameLbl) == LV_LABEL_LONG_DOT);
  }

  // Waarschuwing: verwachting boven +100 cm
  ui::setStation("Hoek van Holland", 1.5, false);
  ui::showData(d);
  ui::setWarnLevel(100);
  render();
  savePpm("scherm_waarschuwing.ppm");
  // Grenzen van Rijkswaterstaat (hier verlaagd zodat de verwachting ze haalt)
  CHECK(findButton(scr, "alarm +100") != nullptr);  // eigen grens als lijn met label
  const int16_t testLevels[4] = {100, 130, ui::NO_LEVEL, ui::NO_LEVEL};
  ui::setRwsLevels(testLevels, -80);
  ui::setWarnLevel(-1);
  render();
  savePpm("scherm_alarm_rws.ppm");
  {  // statusregel: tijd van de meting, dan de melding (zonder max/min)
    lv_obj_t *st = findText(scr, "Verhoogde waterstand");
    CHECK(st != nullptr);
    if (st) {
      printf("  status: %s\n", lv_label_get_text(st));
      CHECK(isdigit((unsigned char)lv_label_get_text(st)[0]) || strncmp(lv_label_get_text(st), "Data van", 8) == 0);
      CHECK(strstr(lv_label_get_text(st), "max") == nullptr);
    }
  }
  // Alleen een ondergrens die de verwachting haalt: verlaagde waterstand
  const int16_t noUpper[4] = {ui::NO_LEVEL, ui::NO_LEVEL, ui::NO_LEVEL, ui::NO_LEVEL};
  ui::setRwsLevels(noUpper, -30);
  render();
  savePpm("scherm_alarm_laag.ppm");
  CHECK(findText(scr, "Verlaagde waterstand") != nullptr);
  CHECK(findButton(scr, "verlaagd ") != nullptr);
  // Een eigen grens die het water niet haalt staat toch als lijn in de grafiek
  ui::setRwsLevels(nullptr);
  ui::setWarnLevel(300);
  render();
  savePpm("scherm_alarm_eigen.ppm");
  CHECK(findButton(scr, "alarm +300") != nullptr);

  // Alarm in de instellingen: Uit / RWS / Eigen
  {
    lv_event_send(chart, LV_EVENT_LONG_PRESSED, nullptr);
    lv_obj_t *settingsW = lv_obj_get_parent(findButton(scr, "Meetpunt:"));
    lv_obj_t *rws = findButton(settingsW, "RWS");
    lv_obj_t *own = findButton(settingsW, "Eigen");
    CHECK(rws && own);
    if (rws) lv_event_send(rws, LV_EVENT_CLICKED, nullptr);
    render();
    CHECK(rws && lv_obj_has_state(rws, LV_STATE_CHECKED));
    if (own) lv_event_send(own, LV_EVENT_CLICKED, nullptr);  // terug naar het laatste eigen niveau
    render();
    CHECK(own && lv_obj_has_state(own, LV_STATE_CHECKED));
    CHECK(findButton(settingsW, "+300") != nullptr);
    if (rws) lv_event_send(rws, LV_EVENT_CLICKED, nullptr);
    lv_obj_scroll_to_y(settingsW, 300, LV_ANIM_OFF);
    render();
    savePpm("scherm_instellingen_alarm.ppm");
    lv_obj_scroll_to_y(settingsW, 0, LV_ANIM_OFF);
    if (lv_obj_t *k = findClose(settingsW)) lv_event_send(k, LV_EVENT_CLICKED, nullptr);
  }
  ui::setWarnLevel(0);

  // Eén vinger in de grafiek: de cursorlijn volgt de vinger, het grote getal het tijdstip
  {
    auto touch1 = [](int x, int y) {
      int16_t xs[1] = {(int16_t)x}, ys[1] = {(int16_t)y};
      ui::touch(1, xs, ys);
    };
    auto isShown = [&](const char *text) {
      lv_obj_t *o = findButton(scr, text);
      return o && !lv_obj_has_flag(o, LV_OBJ_FLAG_HIDDEN);
    };
    // Klein scherm (320x240): coördinaten van het brede scherm schalen
    const bool klein = W <= 400;
    auto sx = [&](int v) { return klein ? v * W / 800 : v; };
    const int cx = W / 2, cy = klein ? 170 : 300;
    touch1(cx, cy);
    touch1(cx - sx(60), cy);
    touch1(cx - sx(160), cy);  // naar links: terug in de tijd
    ui::touch(0, nullptr, nullptr);
    render();
    savePpm("scherm_slepen_terug.ppm");
    CHECK(isShown("Nu"));
    CHECK(findButton(scr, "gemeten ") != nullptr);
    lv_event_send(chart, LV_EVENT_SHORT_CLICKED, nullptr);  // hoort bij het slepen: niets doen
    render();
    CHECK(isShown("Nu"));
    touch1(cx, cy);
    touch1(cx + sx(200), cy);
    touch1(W - 2, cy);  // helemaal naar rechts: het eind van de grafiek
    ui::touch(0, nullptr, nullptr);
    render();
    savePpm("scherm_slepen_vooruit.ppm");
    CHECK(findButton(scr, "verwacht ") != nullptr);
    {  // de cursorlijn (verticaal, boven de grafiek uitstekend) staat aan de rechterrand
      bool atEdge = false;
      std::function<void(lv_obj_t *)> scan = [&](lv_obj_t *o) {
        if (lv_obj_check_type(o, &lv_line_class) && !lv_obj_has_flag(o, LV_OBJ_FLAG_HIDDEN)) {
          auto *ln = (lv_line_t *)o;
          if (ln->point_num == 2 && ln->point_array[0].x == ln->point_array[1].x &&
              ln->point_array[0].x >= W - 80)
            atEdge = true;
        }
        for (uint32_t i = 0; i < lv_obj_get_child_cnt(o); ++i) scan(lv_obj_get_child(o, i));
      };
      scan(scr);
      CHECK(atEdge);
    }
    // Twee vingers samen: de grafiek schuift; de y-as wordt dan alleen ruimer
    {
      auto *ch = (lv_chart_t *)chart;
      int16_t qx[2] = {(int16_t)(cx - 50), (int16_t)(cx + 50)}, qy[2] = {(int16_t)cy, (int16_t)cy};
      ui::touch(2, qx, qy);
      int lo = ch->ymin[0], hi = ch->ymax[0];
      bool steady = true;
      for (int k = 1; k <= 30; ++k) {
        qx[0] = cx - 50 + k * 10;
        qx[1] = cx + 50 + k * 10;
        ui::touch(2, qx, qy);
        if (ch->ymin[0] > lo || ch->ymax[0] < hi) steady = false;
        lo = ch->ymin[0];
        hi = ch->ymax[0];
      }
      CHECK(steady);
      ui::touch(0, nullptr, nullptr);
    }
    // Dubbeltik: terug naar nu
    touch1(cx, cy);
    ui::touch(0, nullptr, nullptr);
    lv_event_send(chart, LV_EVENT_SHORT_CLICKED, nullptr);
    touch1(cx, cy);
    ui::touch(0, nullptr, nullptr);
    lv_event_send(chart, LV_EVENT_SHORT_CLICKED, nullptr);
    render();
    CHECK(!isShown("Nu"));
    CHECK(findButton(scr, "gemeten ") == nullptr && findButton(scr, "verwacht ") == nullptr);
    // Knijpen: inzoomen rond het midden
    int16_t px[2] = {(int16_t)(cx - sx(40)), (int16_t)(cx + sx(40))}, py[2] = {(int16_t)cy, (int16_t)cy};
    ui::touch(2, px, py);
    px[0] = cx - sx(120);
    px[1] = cx + sx(120);
    ui::touch(2, px, py);
    ui::touch(0, nullptr, nullptr);
    render();
    savePpm("scherm_zoom_in.ppm");
    CHECK(isShown("Nu"));
    lv_obj_t *nowBtn = findButton(scr, "Nu");
    if (nowBtn) lv_event_send(nowBtn, LV_EVENT_CLICKED, nullptr);
    render();
    CHECK(!isShown("Nu"));
    // Uitzoomen tot 48 uur
    px[0] = cx - sx(150);
    px[1] = cx + sx(150);
    ui::touch(2, px, py);
    px[0] = cx - sx(10);
    px[1] = cx + sx(10);
    ui::touch(2, px, py);
    ui::touch(0, nullptr, nullptr);
    render();
    savePpm("scherm_zoom_uit.ppm");
    if (nowBtn) lv_event_send(nowBtn, LV_EVENT_CLICKED, nullptr);

    // Vegen over naam en getal: volgend meetpunt op afstand
    ui::setHome(51.8133, 4.6901, "");
    ui::setStationCode("dordrecht.oudemaas.benedenmerwede");
    strcpy(pickedCode, "-");
    const int ty = klein ? 60 : 110;
    touch1(klein ? 200 : 350, ty);
    touch1(klein ? 150 : 250, ty + 2);
    touch1(klein ? 100 : 180, ty + 5);
    ui::touch(0, nullptr, nullptr);
    CHECK(strcmp(pickedCode, "-") != 0 && strcmp(pickedCode, "dordrecht.oudemaas.benedenmerwede") != 0);
    printf("  veeg vanaf Dordrecht: %s\n", pickedCode);
    // Terug vegen: weer Dordrecht
    touch1(klein ? 100 : 180, ty);
    touch1(klein ? 200 : 350, ty + 2);
    ui::touch(0, nullptr, nullptr);
    CHECK(strcmp(pickedCode, "dordrecht.oudemaas.benedenmerwede") == 0);
    render();
  }

  // Grootste zoomniveau
  ui::setWindow(24, 24);
  render();
  savePpm("scherm_24_24.ppm");
  ui::setWindow(6, 6);

  // Nachtmodus: alles rood
  night = true;
  lv_obj_invalidate(scr);
  render();
  savePpm("scherm_nacht.ppm");
  night = false;
  lv_obj_invalidate(scr);

  // Meetpunt met alleen een meting (Nijkerk, Nuldernauw)
  {
    static Data m;
    m = d;
    for (int i = 0; i < GRID_SLOTS; ++i) m.values[VERWACHTING][i] = m.values[ASTRONOMISCH][i] = NO_VALUE;
    ui::setStation("Nijkerk, Nuldernauw", 3.2, true);
    ui::showData(m);
    render();
    savePpm("scherm_alleen_meting.ppm");
    ui::setStation("Hoek van Holland", 1.5, false);
    ui::showData(d);
  }

  // Lijst op afstand vanaf Nijkerk, met "alleen meting" en "Meer meetpunten"
  ui::setHome(52.2629, 5.4754, "");
  ui::setAllStations(false);
  lv_obj_t *pill1 = findButton(scr, "Meetpunt:");
  if (pill1) lv_event_send(pill1, LV_EVENT_CLICKED, nullptr);
  render();
  savePpm("scherm_meetpunt_standaard.ppm");
  CHECK(findButton(lv_obj_get_child(scr, -1), "Nijkerk, Nuldernauw") == nullptr);
  CHECK(findButton(lv_obj_get_child(scr, -1), "Nijkerk, Nijkerkernauw") != nullptr);
  if (lv_obj_t *t = findClose(lv_obj_get_child(scr, -1))) lv_event_send(t, LV_EVENT_CLICKED, nullptr);
  ui::setAllStations(true);
  lv_obj_t *pill2 = findButton(scr, "Meetpunt:");
  if (pill2) lv_event_send(pill2, LV_EVENT_CLICKED, nullptr);
  render();
  savePpm("scherm_meetpunt_nijkerk.ppm");
  lv_obj_t *more = findButton(lv_obj_get_child(scr, -1), "Meer meetpunten");
  CHECK(more != nullptr);
  lv_obj_t *plist = more ? lv_obj_get_parent(more) : nullptr;
  uint32_t before = plist ? lv_obj_get_child_cnt(plist) : 0;
  if (more) lv_event_send(more, LV_EVENT_CLICKED, nullptr);
  render();
  // Volgende pagina: Automatisch, Vorige, 40 meetpunten, Meer (nooit honderden rijen)
  CHECK(plist && before == 1 + 40 + 1 && lv_obj_get_child_cnt(plist) == 1 + 1 + 40 + 1);
  CHECK(findButton(lv_obj_get_child(scr, -1), "Vorige meetpunten") != nullptr);
  savePpm("scherm_meetpunt_meer.ppm");
  // Op naam sorteren: de lijst begint met de A
  lv_obj_t *sortBtn = findButton(lv_obj_get_child(scr, -1), "A-Z");
  CHECK(sortBtn != nullptr);
  if (sortBtn) lv_event_send(sortBtn, LV_EVENT_CLICKED, nullptr);
  render();
  CHECK(sortBtn && lv_obj_has_state(sortBtn, LV_STATE_CHECKED));
  savePpm("scherm_meetpunt_naam.ppm");
  if (lv_obj_t *near = findButton(lv_obj_get_child(scr, -1), "Dichtbij")) lv_event_send(near, LV_EVENT_CLICKED, nullptr);
  lv_obj_t *terug = findClose(lv_obj_get_child(scr, -1));
  if (terug) lv_event_send(terug, LV_EVENT_CLICKED, nullptr);
  lv_obj_t *klaar2 = findClose(lv_obj_get_parent(pill2));
  if (klaar2) lv_event_send(klaar2, LV_EVENT_CLICKED, nullptr);
  ui::setHome(51.8133, 4.6901, "");
  // Ver weg gekozen meetpunt (Delfzijl, ruim 150e op afstand): bovenaan in de lijst,
  // zonder alle rijen ervoor te maken (dat liet het board herstarten).
  ui::setHome(51.8133, 4.6901, "delfzijl");
  ui::setAllStations(false);
  if (lv_obj_t *p3 = findButton(scr, "Meetpunt:")) lv_event_send(p3, LV_EVENT_CLICKED, nullptr);
  render();
  savePpm("scherm_meetpunt_ver.ppm");
  {
    lv_obj_t *dz = findButton(lv_obj_get_child(scr, -1), "Delfzijl");
    CHECK(dz != nullptr);
    lv_obj_t *dl = dz ? lv_obj_get_parent(dz) : nullptr;
    CHECK(dl && lv_obj_get_index(dz) == 1);                  // direct onder Automatisch
    CHECK(dl && lv_obj_get_child_cnt(dl) <= 1 + 1 + 40 + 1);  // geen honderden rijen
    if (lv_obj_t *t = findClose(lv_obj_get_child(scr, -1))) lv_event_send(t, LV_EVENT_CLICKED, nullptr);
  }
  ui::setHome(51.8133, 4.6901, "");
  render();

  // Tik op de maan: zon en maan
  lv_obj_t *moon = findType(scr, &lv_canvas_class);
  CHECK(moon != nullptr);
  if (moon) lv_event_send(moon, LV_EVENT_CLICKED, nullptr);
  render();
  savePpm("scherm_maan.ppm");

  testNewScreens(d, now);

  if (failures) {
    fprintf(stderr, "%d test(s) mislukt\n", failures);
    return 1;
  }
  printf("Alle tests geslaagd\n");
  return 0;
}
