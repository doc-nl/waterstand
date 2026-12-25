// Snelle tests op de pc voor alleen de logica (zonder LVGL): grenzen en alarm, randgevallen bij
// het inlezen van Rijkswaterstaat, spring- en doodtij en de tabellen met meetpunten en grenzen.
// Dezelfde gevallen staan in android/test/LogicTest.java en ios/Tests/main.swift.
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <set>
#include <string>

#include "alat.h"
#include "getij.h"
#include "getij_voorbeeld.h"
#include "grenzen.h"
#include "rws_parse.h"
#include "taal.h"
#include "waterdata.h"
#include "wind.h"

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

// Getijkalender op een echt antwoord van Rijkswaterstaat, 25 december 2026
static void testCalendar() {
  static getij::Period p;
  const time_t now = 1798232400;  // 25 dec 2026 22:00
  p.begin("hoekvanholland", now, 0);
  // Achterstevoren toevoegen: finish() rekent op volgorde van tijd
  const int n = sizeof(GETIJ_HOEKVANHOLLAND) / sizeof(GETIJ_HOEKVANHOLLAND[0]);
  for (int i = n - 1; i >= 0; --i) p.add((time_t)GETIJ_HOEKVANHOLLAND[i].time, GETIJ_HOEKVANHOLLAND[i].cm);
  p.add(now, 999999999);  // geen waarde: overslaan
  CHECK(p.count == n);
  p.finish();
  CHECK(p.valid && p.covers(now) && p.dayOf(now) == getij::MARGIN);
  CHECK(!p.covers(now - 86400) && !p.covers(now + 28 * 86400));
  for (int i = 1; i < p.count; ++i) CHECK(p.extremes[i - 1].time < p.extremes[i].time);
  // Volle maan 24 dec, nieuwe maan 7 jan, volle maan 22 jan: springtij hooguit vier dagen later.
  const int spring = p.next(getij::SPRING, getij::MARGIN), neap = p.next(getij::NEAP, getij::MARGIN);
  CHECK(spring >= getij::MARGIN && spring <= getij::MARGIN + 3);
  CHECK(neap > spring && neap <= getij::MARGIN + 10);
  if (spring >= 0 && neap >= 0) {
    printf("  springtij dag %d (%.0f cm), doodtij dag %d (%.0f cm)\n", spring - getij::MARGIN, p.range[spring],
           neap - getij::MARGIN, p.range[neap]);
    CHECK(p.range[spring] > p.range[neap] + 20);
    CHECK(p.next(getij::SPRING, spring + 1) > neap);
  }
  CHECK(p.quarter[getij::MARGIN - 1] == 2);
  for (int d = getij::MARGIN; d < getij::MARGIN + getij::DAYS; ++d) CHECK(p.range[d] > 80 && p.range[d] < 260);
  // Volgende bladzijde sluit aan; middernacht klopt ook over de zomertijd heen
  static getij::Period q;
  q.begin("hoekvanholland", now, 1);
  CHECK(q.dayStart[getij::MARGIN] == p.dayStart[getij::MARGIN + getij::DAYS]);
  q.begin("hoekvanholland", now, 3);  // 19 maart t/m 15 april
  for (int d = 0; d < getij::TOTAL; ++d) {
    long h = (q.dayStart[d + 1] - q.dayStart[d]) / 3600;
    CHECK(h == 24 || h == 23);
  }
  // Zonder getij: geen springtij en geen crash
  q.finish();
  CHECK(q.valid && q.count == 0 && q.next(getij::SPRING, 0) == -1 && q.range[10] < 0);
}

static void testWind() {
  JsonDocument doc;
  deserializeJson(doc, "{\"current\":{\"time\":1796211600,\"wind_speed_10m\":8.4,\"wind_direction_10m\":225,\"wind_gusts_10m\":14},"
                       "\"hourly\":{\"time\":[1796209200,1796212800,1796216400,1796220000,1796223600,1796227200,1796230800,1796234400],"
                       "\"wind_speed_10m\":[8,8,9,null,10,11,12,13],\"wind_direction_10m\":[225,230,240,250,255,260,270,350],"
                       "\"wind_gusts_10m\":[12,13,14,15,16,17,21,18]}}");
  Wind w;
  CHECK(wind::parse(doc, w) && w.valid);
  CHECK(wind::beaufort(w.now.speed) == 5 && wind::beaufort(w.now.gust) == 7 && wind::gustsMatter(w.now));
  CHECK(strcmp(wind::compass(w.now.from), "ZW") == 0 && strcmp(wind::compass(350), "N") == 0);
  CHECK(w.maxGust.gust == 21 && w.maxGust.time == 1796230800);
  CHECK(w.aheadCount == 2 && w.ahead[0].time == 1796223600 && w.ahead[1].time == 1796234400);
  CHECK(wind::beaufort(0) == 0 && wind::beaufort(33) == 12);
  deserializeJson(doc, "{\"error\":true}");
  CHECK(!wind::parse(doc, w) && !w.valid);
}

static void testAlatTable() {
  CHECK(napAboveAlat("hoekvanholland") > 0 && napAboveAlat("vlissingen") > napAboveAlat("hoekvanholland"));
  CHECK(napAboveAlat("maastricht.borgharen.beneden") == 0 && napAboveAlat("") == 0);
  for (const auto &a : NAP_BOVEN_ALAT) CHECK(findStation(a.code) != nullptr);
}

static void testLanguage() {
  char v[8] = "6.2";
  taal::decimaal(v);
  CHECK(strcmp(v, "6,2") == 0 && strcmp(L("springtij"), "springtij") == 0);
  taal::zet(taal::EN);
  strcpy(v, "6.2");
  taal::decimaal(v);
  CHECK(strcmp(v, "6.2") == 0);
  // Halverend zoeken: eerste, laatste en teksten met \\n en # moeten te vinden zijn
  CHECK(strcmp(L("springtij"), "spring tide") == 0 && strcmp(L("zwak"), "weak") == 0 && strcmp(L(" om %s"), " at %s") == 0);
  CHECK(strcmp(L("Verbinden met\n%s..."), "Connecting to\n%s...") == 0 && strcmp(L("onbekend iets"), "onbekend iets") == 0);
  taal::zet(taal::NL);
}

int runLogicTests() {
  testLevels();
  testSineTides();
  testRimpelVoorLaagwater();
  testParsing();
  testSpringNeap();
  testTables();
  testCalendar();
  testWind();
  testAlatTable();
  testLanguage();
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
