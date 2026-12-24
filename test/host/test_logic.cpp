// Snelle tests op de pc voor alleen de logica (zonder LVGL): grenzen en alarm, randgevallen bij
// het inlezen van Rijkswaterstaat, spring- en doodtij en de tabellen met meetpunten en grenzen.
// Dezelfde gevallen staan in android/test/LogicTest.java en ios/Tests/main.swift.
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <set>
#include <string>

#include "grenzen.h"
#include "rws_parse.h"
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

static const time_t NOW = 1796211600;  // 2026-12-02 11:40 UTC

// Verwachting als sinus (100 cm, periode 12 uur) met metingen tot nu.
static void sine(Data &d) {
  d.reset(NOW);
  for (int i = 0; i < GRID_SLOTS; ++i) {
    time_t t = d.gridStart + (time_t)i * SLOT_SECONDS;
    double h = (double)(t - NOW) / 3600.0;
    d.put(VERWACHTING, t, 100 * sin(2 * M_PI * h / 12));
  }
  for (int k = -12; k <= 0; ++k) d.put(METING, NOW + k * 600, 100 * sin(2 * M_PI * (k / 6.0) / 12));
  d.valid = true;
}

static void testLevels() {
  static Data d;
  sine(d);
  CHECK(d.lastMeasurement == 0);
  Exceedance e = checkLevel(d, 90);
  CHECK(!e.active && e.expected && e.peak == 100);
  CHECK(e.time > NOW && e.time < NOW + 3 * 3600);
  e = checkLevel(d, 0);
  CHECK(e.active && e.time == NOW && e.peak == 100);
  e = checkLevel(d, 150);
  CHECK(!e.active && !e.expected);
  e = checkBelow(d, -90);
  CHECK(!e.active && e.expected && e.peak == -100);
  CHECK(e.time > NOW + 6 * 3600 && e.time < NOW + 9 * 3600);
  CHECK(!checkBelow(d, -150).expected);
  static Data leeg;
  leeg.reset(NOW);
  CHECK(!checkLevel(leeg, -1000).expected && !checkBelow(leeg, 1000).expected);
  CHECK(trend(d) == 1);
}

// Gewone sinus vanaf nu: een hoog- en laagwater zonder agger, op de goede tijd.
static void testSineTides() {
  static Data d;
  d.reset(NOW);
  for (int i = NOW_SLOT; i < GRID_SLOTS; ++i) {
    time_t t = d.gridStart + (time_t)i * SLOT_SECONDS;
    double h = (i - NOW_SLOT) / 6.0;
    d.put(VERWACHTING, t, 100 * sin(2 * M_PI * (h - 3) / 12.42));
  }
  d.valid = true;
  TideInfo ti = nextTides(d, NOW);
  CHECK(ti.hw.valid && ti.lw.valid);
  CHECK(abs(ti.hw.value - 100) <= 1 && abs(ti.lw.value + 100) <= 1);
  CHECK(!ti.agger);
  long hwMin = (long)(ti.hw.time - NOW) / 60;
  CHECK(labs(hwMin - 366) <= 10);
  CHECK(!shownTides(d, NOW).hw.valid);  // zonder astronomisch geen HW/LW
  d.put(ASTRONOMISCH, NOW, 0);
  CHECK(shownTides(d, NOW).hw.valid);   // met astronomisch wel
}

// Hoek van Holland, 26-11-2026: na een agger eerst een rimpel (-69), dan pas het echte laagwater (-73).
static void testRimpelVoorLaagwater() {
  static const int p[][2] = {{-38, 116}, {-7, -79}, {0, -61}, {6, -69}, {8, -69}, {9, -68}, {11, -68}, {15, -73}, {20, -59}, {35, 129}, {73, -82}, {100, 140}};
  static Data d;
  d.reset(NOW);
  for (size_t k = 0; k + 1 < sizeof(p) / sizeof(p[0]); ++k)
    for (int i = p[k][0]; i <= p[k + 1][0]; ++i)
      d.put(VERWACHTING, NOW + i * 600, p[k][1] + (double)(i - p[k][0]) / (p[k + 1][0] - p[k][0]) * (p[k + 1][1] - p[k][1]));
  d.valid = true;
  TideInfo ti = nextTides(d, NOW);
  CHECK(ti.lw.valid && ti.lw.value == -73 && ti.lw.time == NOW + 15 * 600);
  CHECK(ti.agger && ti.lw2.value == -79);
}

static int store(const char *json, Data &d) {
  JsonDocument filter;
  rws::buildFilter(filter);
  JsonDocument doc;
  if (deserializeJson(doc, json, DeserializationOption::Filter(filter))) return -1;
  return rws::storeMeasurements(doc, METING, d);
}

static void testParsing() {
  static Data d;
  d.reset(NOW);
  CHECK(store("{}", d) == 0);
  CHECK(store("{\"WaarnemingenLijst\":[]}", d) == 0);
  CHECK(store("{\"WaarnemingenLijst\":{\"x\":1}}", d) == 0);  // verkeerd type
  const char *body =
      "{\"WaarnemingenLijst\":[{\"MetingenLijst\":["
      "{\"Tijdstip\":\"2026-12-02T12:40:00.000+01:00\",\"Meetwaarde\":{\"Waarde_Numeriek\":12.4}},"
      "{\"Tijdstip\":\"2026-12-02T12:50:00.000+01:00\",\"Meetwaarde\":{\"Waarde_Numeriek\":999999999}},"
      "{\"Tijdstip\":\"kapot\",\"Meetwaarde\":{\"Waarde_Numeriek\":5}},"
      "{\"Tijdstip\":\"2026-12-02T12:30:00.000+01:00\"},"
      "{\"Tijdstip\":\"2030-01-01T00:00:00Z\",\"Meetwaarde\":{\"Waarde_Numeriek\":5}}"
      "]}]}";
  CHECK(store(body, d) == 1);
  CHECK(d.lastMeasurement == 12);
  // Met een filter slaat ArduinoJson onleesbare invoer over: geen fout, maar ook geen waarden.
  CHECK(store("geen json", d) <= 0 && store("<html>fout</html>", d) <= 0);
  CHECK(d.lastMeasurement == 12);
  time_t t;
  CHECK(parseIsoTime("2026-12-02T10:40:00-01:00", t) && t == NOW);
  CHECK(!parseIsoTime("2026-12-02T11:40", t));
  char buf[40];
  formatIsoTime(NOW, buf, sizeof(buf));
  CHECK(parseIsoTime(buf, t) && t == NOW);
  // Een te kleine buffer mag niet overlopen
  char klein[8];
  memset(klein, 'x', sizeof(klein));
  formatIsoTime(NOW, klein, sizeof(klein));
  CHECK(memchr(klein, 0, sizeof(klein)) != nullptr);
}

static void testSpringNeap() {
  time_t t;
  parseIsoTime("2026-12-26T12:00:00Z", t);  // ~2 dagen na volle maan
  CHECK(springNeap(t) == 1);
  parseIsoTime("2026-12-11T12:00:00Z", t);  // ~2 dagen na nieuwe maan
  CHECK(springNeap(t) == 1);
  parseIsoTime("2026-12-19T12:00:00Z", t);  // ~2 dagen na eerste kwartier
  CHECK(springNeap(t) == -1);
  for (time_t s = NOW; s < NOW + 40L * 86400; s += 3600) {
    double p = moonPhase(s);
    if (p < 0 || p >= 1) {
      CHECK(p >= 0 && p < 1);
      break;
    }
  }
}

static void testTables() {
  std::set<std::string> codes;
  for (int i = 0; i < AANTAL_STATIONS; ++i) {
    const Station &s = STATIONS[i];
    CHECK(codes.insert(s.code).second);
    CHECK((s.lat > 50.5f && s.lat < 56.0f && s.lon > 2.0f && s.lon < 7.3f) ||  // Nederland en Noordzee
          (s.lat > 11.0f && s.lat < 19.0f && s.lon > -70.0f && s.lon < -62.0f));  // Caribisch Nederland
    CHECK(s.naam[0] != 0);
    CHECK(findStation(s.code) && strcmp(findStation(s.code)->code, s.code) == 0);
    if (s.full()) {
      double km;
      nearestStation(s.lat, s.lon, &km);
      CHECK(km < 0.5);
    }
  }
  int n = 0;
  for (int i = 0; i < AANTAL_GRENZEN; ++i) {
    const Grenzen &g = GRENZEN[i];
    CHECK(findStation(g.code) != nullptr);
    if (i > 0) CHECK(strcmp(GRENZEN[i - 1].code, g.code) < 0);  // gesorteerd en uniek
    int16_t upper[4] = {g.lichtVerhoogd, g.verhoogd, g.hoogwater, g.extreem};
    int prev = INT16_MIN;
    for (int16_t u : upper) {
      if (u == GEEN_GRENS) continue;
      CHECK(u >= prev);
      prev = u;
      if (g.verlaagd != GEEN_GRENS) CHECK(g.verlaagd < u);
    }
    ++n;
  }
  CHECK(n > 50);
}

int runLogicTests() {
  testLevels();
  testSineTides();
  testRimpelVoorLaagwater();
  testParsing();
  testSpringNeap();
  testTables();
  return failures;
}

#ifdef LOGIC_MAIN
int main() {
  setenv("TZ", "CET-1CEST,M3.5.0,M10.5.0/3", 1);
  tzset();
  int f = runLogicTests();
  puts(f == 0 ? "Alle logica-tests geslaagd" : "Logica-tests mislukt");
  return f == 0 ? 0 : 1;
}
#endif
