// Scherm volgens de mockup "Waterstand rond scherm":
//   meetpunt en status bovenaan, groot getal met trend, legenda met actuele
//   verwachting/astro/opzet, grafiek (x 82-408, y 214-370), eerstvolgend HW/LW
//   onderaan en een tandwiel voor de instellingen.
// Bediening van de grafiek: een tik of een vinger = cursor (het grote getal toont de stand op dat
// moment), twee vingers = knijpen en schuiven, dubbeltik of de knop "Nu" = terug naar nu,
// lang drukken = instellingen. Veeg over naam of getal =
// volgend of vorig meetpunt op afstand.
//
// Op een breed scherm (800x480) staan meetpunt, getal, maan en HW/LW in een
// band bovenaan en loopt de grafiek over de hele breedte eronder. De
// instellingen staan dan in twee kolommen.
//
// Op een klein liggend scherm (320x240) staat alles compacter: meetpunt en
// status bovenaan, getal links met HW/LW rechts ervan, een smalle legenda en
// de grafiek over de hele breedte. De maan is klein (tik voor zon en maan) en
// de instellingen schuiven verticaal.
// Welke opmaak wordt gekozen hangt alleen af van de afmetingen van het LVGL-scherm.

#include "ui.h"
#include "ui_delen.h"
#include "ui_instellen.h"
#include "ui_kalender.h"

#include <lvgl.h>
#include <math.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <strings.h>
#include <time.h>

#include <new>

#include "fonts/fonts.h"
#include "astro.h"
#include "taal.h"
#include "versie.h"
#include "wind.h"

namespace ui {

using namespace waterdata;

void renderSetup();  // ook gebruikt door ui_instellen.cpp

// ---- Gedeeld met ui_instellen.cpp (zie ui_delen.h) ------------------------------------
namespace delen {

int SCR_W = 480, SCR_H = 480;
bool wide = false, small = false;
const lv_font_t *fSmall = &font_m14;    // status, aslabels, agger, maan
const lv_font_t *fLegend = &font_sb15;  // legenda, namen in de lijst
const lv_font_t *fUnit = &font_sb16;    // cm NAP, trend, knoppen

const char *const MINUS = "\xE2\x88\x92";
const char *const DOT = "\xC2\xB7";

void fmtSigned(char *buf, size_t len, int v) {
  if (v > 0) snprintf(buf, len, "+%d", v);
  else if (v < 0) snprintf(buf, len, "%s%d", MINUS, -v);
  else snprintf(buf, len, "0");
}

void fmtClock(time_t t, char *buf, size_t len) {
  struct tm tmv;
  localtime_r(&t, &tmv);
  snprintf(buf, len, "%02d:%02d", tmv.tm_hour, tmv.tm_min);
}

const char *weekday(int wday) {
  static const char *const NAMES[7] = {"zo", "ma", "di", "wo", "do", "vr", "za"};
  return L(NAMES[wday]);
}

const char *monthName(int mon) {
  static const char *const NAMES[12] = {"jan", "feb", "mrt", "apr", "mei", "jun", "jul", "aug", "sep", "okt", "nov", "dec"};
  return L(NAMES[mon]);
}

void fmtDayClock(time_t t, time_t now, char *buf, size_t len) {
  struct tm a, b;
  localtime_r(&t, &a);
  localtime_r(&now, &b);
  if (a.tm_yday == b.tm_yday && a.tm_year == b.tm_year) fmtClock(t, buf, len);
  else snprintf(buf, len, "%s %02d:%02d", weekday(a.tm_wday), a.tm_hour, a.tm_min);
}

lv_obj_t *label(lv_obj_t *parent, const lv_font_t *font, uint32_t color, const char *text) {
  lv_obj_t *l = lv_label_create(parent);
  lv_obj_set_style_text_font(l, font, 0);
  lv_obj_set_style_text_color(l, c(color), 0);
  lv_label_set_text(l, text);
  return l;
}

lv_obj_t *box(lv_obj_t *parent) {
  lv_obj_t *o = lv_obj_create(parent);
  lv_obj_remove_style_all(o);
  lv_obj_clear_flag(o, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_clear_flag(o, LV_OBJ_FLAG_CLICKABLE);
  return o;
}

void styleRoundButton(lv_obj_t *b, int w, int h, uint32_t bg) {
  lv_obj_set_size(b, w, h);
  lv_obj_set_style_radius(b, LV_RADIUS_CIRCLE, 0);
  lv_obj_set_style_bg_color(b, c(bg), 0);
  lv_obj_set_style_bg_color(b, c(BTN_PR), LV_STATE_PRESSED);
  lv_obj_set_style_bg_opa(b, LV_OPA_30, LV_STATE_DISABLED);
  lv_obj_set_style_shadow_width(b, 0, 0);
}

void styleChoice(lv_obj_t *b, bool on) {
  lv_obj_set_style_bg_color(b, c(on ? DONE : BTN), 0);
  lv_obj_set_style_bg_color(b, c(DONE), LV_STATE_CHECKED);  // gaat voor de kleur van het thema
  lv_obj_set_style_border_color(b, c(TEXT), 0);
  lv_obj_set_style_border_width(b, on ? 2 : 0, 0);
  if (on) lv_obj_add_state(b, LV_STATE_CHECKED);
  else lv_obj_clear_state(b, LV_STATE_CHECKED);
}

lv_obj_t *overlay() {
  lv_obj_t *o = lv_obj_create(lv_scr_act());
  lv_obj_remove_style_all(o);
  lv_obj_set_size(o, SCR_W, SCR_H);
  lv_obj_set_style_bg_color(o, c(BG), 0);
  lv_obj_set_style_bg_opa(o, LV_OPA_COVER, 0);
  lv_obj_clear_flag(o, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_add_flag(o, LV_OBJ_FLAG_CLICKABLE);
  return o;
}

lv_obj_t *scrollPage() {
  lv_obj_t *o = overlay();
  lv_obj_add_flag(o, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_set_scroll_dir(o, LV_DIR_VER);
  lv_obj_set_scrollbar_mode(o, LV_SCROLLBAR_MODE_OFF);
  return o;
}

// Het ene sluitkruisje (zoals in de apps): rond vlakje met een kruis. Zonder onClick niet zelf
// klikbaar (maanscherm: een tik valt door en sluit het scherm). Met onClick een knop die blijft
// staan als de pagina schuift.
static void closeButton(lv_obj_t *parent, int x, int y, int size, lv_event_cb_t onClick) {
  lv_obj_t *b = box(parent);
  lv_obj_set_size(b, size, size);
  lv_obj_set_pos(b, x, y);
  lv_obj_set_style_radius(b, LV_RADIUS_CIRCLE, 0);
  // Dicht vlak in de kleur van 20% wit op de achtergrond, zodat schuivende tekst er niet door schijnt
  lv_obj_set_style_bg_color(b, lv_color_mix(c(TEXT), c(BG), LV_OPA_20), 0);
  lv_obj_set_style_bg_opa(b, LV_OPA_COVER, 0);
  if (onClick) {
    lv_obj_add_flag(b, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(b, LV_OBJ_FLAG_FLOATING);  // schuift niet mee
    lv_obj_set_ext_click_area(b, 10);
    lv_obj_set_style_bg_color(b, c(BTN_PR), LV_STATE_PRESSED);
    lv_obj_add_event_cb(b, onClick, LV_EVENT_CLICKED, nullptr);
  } else {
    lv_obj_clear_flag(b, LV_OBJ_FLAG_CLICKABLE);
  }
  static lv_point_t pts[2][2];
  const lv_coord_t a = size * 3 / 10, e = size - a;
  pts[0][0] = {a, a}; pts[0][1] = {e, e};
  pts[1][0] = {e, a}; pts[1][1] = {a, e};
  for (auto &p : pts) {
    lv_obj_t *l = lv_line_create(b);
    lv_line_set_points(l, p, 2);
    lv_obj_set_style_line_width(l, size >= 36 ? 3 : 2, 0);
    lv_obj_set_style_line_color(l, c(TEXT), 0);
    lv_obj_set_style_line_rounded(l, true, 0);
    lv_obj_clear_flag(l, LV_OBJ_FLAG_CLICKABLE);
  }
}

// Kruisje op de vaste plek: rond scherm bovenaan in het midden (de hoeken vallen weg), brede en
// kleine schermen rechtsboven. Op elk scherm dat je kunt sluiten dezelfde plek en maat.
void placeClose(lv_obj_t *parent, lv_event_cb_t onClick) {
  if (small) closeButton(parent, SCR_W - 38, 4, 32, onClick);
  else if (wide) closeButton(parent, SCR_W - 60, 16, 40, onClick);
  else closeButton(parent, (SCR_W - 36) / 2, 4, 36, onClick);
}

}  // namespace delen

using namespace delen;

namespace {

// ---- Maten -------------------------------------------------------------------------
// Grafiek; voor het brede scherm aangepast in setLayout().
int CH_L = 82, CH_R = 408, CH_T = 214, CH_B = 370;
int CH_W = CH_R - CH_L, CH_H = CH_B - CH_T;
int hourDy = 7;      // afstand van de uurlabels onder de grafiek
constexpr int MAX_HOUR_LABELS = 16;
// Instellingen: twee kolommen op het brede scherm, een op het ronde. De maten in
// buildSettings zijn die van het ronde scherm (kolom vanaf x = 70, 340 breed).
int colX[2] = {70, 70}, colDy[2] = {0, 0};
int Y(int roundY, int wideY, int smallY = -1);

// Lettertypes; op het brede scherm groter (de pixels zijn daar kleiner en het
// scherm staat verder weg).
const lv_font_t *fStation = &font_sb18;  // naam meetpunt
const lv_font_t *fExt = &font_sb16;      // hoog- en laagwater
const lv_font_t *fBig = &font_xb86;      // waterstand
const lv_font_t *fGear = &lv_font_montserrat_20;
int moonSize = 30;

void setLayout() {
  SCR_W = lv_disp_get_hor_res(nullptr);
  SCR_H = lv_disp_get_ver_res(nullptr);
  small = SCR_W <= 400 && SCR_H <= 300;
  wide = !small && SCR_W > SCR_H + 100;
  if (small) {
    CH_L = 48;
    CH_R = SCR_W - 10;
    CH_T = 124;
    CH_B = SCR_H - 22;
    hourDy = 3;
    fLegend = &font_m14;
    fStation = &font_sb16;
    fExt = &font_sb15;
    fBig = &font_xb48;
    moonSize = 20;
  } else if (wide) {
    CH_L = 74;
    CH_R = SCR_W - 24;
    CH_T = 206;
    CH_B = SCR_H - 46;
    fSmall = &font_m18;
    fLegend = &font_sb20;
    fUnit = &font_sb22;
    fStation = &font_sb24;
    fExt = &font_sb22;
    fBig = &font_xb112;
    fGear = &lv_font_montserrat_28;
    moonSize = 44;
    colX[0] = SCR_W / 2 - 360;
    colX[1] = SCR_W / 2 + 20;
  }
  CH_W = CH_R - CH_L;
  CH_H = CH_B - CH_T;
}

// Verticale positie op het ronde, brede of kleine scherm.
int Y(int roundY, int wideY, int smallY) { return small && smallY >= 0 ? smallY : wide ? wideY : roundY; }

// Plaats op de instellingen, in maten van het ronde scherm (kolom vanaf x = 70,
// 340 breed). Op het kleine scherm wordt x geschaald naar een kolom van 296
// breed vanaf x = 12; y is daar de echte positie.
void place(lv_obj_t *o, int col, int x, int y) {
  if (small) lv_obj_set_pos(o, 12 + (x - 70) * 296 / 340, y);
  else lv_obj_set_pos(o, colX[col] + x - 70, y + colDy[col]);
}
void placeMid(lv_obj_t *o, int col, int y) {
  if (small) lv_obj_align(o, LV_ALIGN_TOP_MID, 0, y);
  else lv_obj_align(o, LV_ALIGN_TOP_MID, colX[col] + 170 - SCR_W / 2, y + colDy[col]);
}
constexpr int MOON_MAX = 44;  // grootste maan op het hoofdscherm (breed)
// Alarm: WARN_OFF, WARN_RWS of een eigen niveau (veelvoud van 10 cm NAP, nooit 0 of -1).
constexpr int WARN_OFF = 0, WARN_RWS = -1;
bool isCustom(int mode) { return mode != WARN_OFF && mode != WARN_RWS; }

constexpr int WINDOW_MAX = 24;                      // uren terug of vooruit in de instellingen
constexpr double MIN_SPAN = 1, MAX_SPAN = 48;       // zoomen: zichtbare uren
constexpr int SWIPE_MIN = 80;                       // pixels voor een veeg naar een ander meetpunt

// ---- Toestand ----------------------------------------------------------------------
Data shown;
int hoursBack = 6, hoursAhead = 6, brightness = 80;
double stationKm = 0;
time_t clockNow = 0;  // laatst bekende tijd (via tick of het ophaalmoment)
Callbacks cb;
char statusText[96] = "";
Status statusKind = Status::Info;
uint32_t toastUntil = 0;
char toastText[48] = "";
int rangeLo = -100, rangeHi = 100, rangeStep = 50;
// Tijdens slepen of knijpen mag het bereik van de y-as alleen ruimer worden, zodat
// de lijnen niet op en neer springen als een top in of uit beeld schuift.
bool rangeHold = false;
int nowIndex = 0;  // index van "nu" binnen de punten van de grafiek
int chartThin = 1;  // 2: grafiek toont om de 20 minuten een punt (klein scherm)

// Zichtbaar venster: begin en lengte in uren ten opzichte van nu. Zonder slepen of
// zoomen volgt het hoursBack/hoursAhead (viewCustom = false).
double viewStart = -6, viewSpan = 12;
bool viewCustom = false;
int viewFirst = 0, viewCount = 2;  // slots van de grafiek (na afronden)
int cursorSlot = NOW_SLOT;         // tijdstip van het grote getal
bool cursorLive = true;            // grote getal = actuele meting
// Met één vinger schuift de gebruiker de cursorlijn zelf over de grafiek (tot aan de
// randen); cursorT is dan het tijdstip in uren ten opzichte van nu.
bool cursorSet = false;
double cursorT = 0;

// ---- Objecten ----------------------------------------------------------------------
lv_obj_t *stationBox, *lblStation, *lblStat, *lblNum, *lblTrend, *bigRow, *lblUnit = nullptr;
lv_obj_t *legend, *lblFcst, *lblAstro, *lblOpzet;
lv_obj_t *chart, *futureBg, *nowLine, *dotHalo, *dotCore, *cursorLine, *btnNow;
lv_point_t nowLinePts[2], cursorLinePts[2];
lv_chart_series_t *series[SERIES_COUNT];
lv_obj_t *hourLbl[MAX_HOUR_LABELS], *hourTick[MAX_HOUR_LABELS];
lv_obj_t *edgeLbl[2];  // links en rechts onder de grafiek: hoe ver die reikt ("-12 uur")
lv_obj_t *lblSource, *lblExt, *lblAgger, *lblExtra, *lblWind;
Extra shownExtra;       // watertemperatuur en afvoer
int extraParts = EXTRA_ALL;  // instellingen: wind, temperatuur, afvoer
// Regels onder hoog- en laagwater: agger, water (temperatuur en afvoer) en wind. Passen ze niet
// allemaal, dan wisselen ze elkaar elke 6 seconden af.
enum SubLine { SUB_AGGER, SUB_WATER, SUB_WIND, SUB_LINES };
bool hasSub[SUB_LINES] = {};
int subTurn = 0;
uint32_t subSwitchAt = 0;
int subY = 0;           // bovenkant van de eerste regel
bool alatOn = false;    // hoogtes t.o.v. ALAT (als het meetpunt dat heeft)
getij::Period *tide = nullptr;  // astronomisch getij vanaf vandaag (in PSRAM): springtij en doodtij
lv_obj_t *swFcst, *swAstro;  // kleurvakjes in de legenda
lv_obj_t *moonCanvas, *lblMoon, *btnCal = nullptr;
lv_color_t moonBuf[MOON_MAX * MOON_MAX];
lv_obj_t *pillTitle, *pillSub, *picker, *pickerList = nullptr, *pickerSort[2] = {nullptr, nullptr};
lv_obj_t *infoScreen = nullptr;
lv_obj_t *nightSeg[3], *swAll, *lblNightSub, *lblWarnSub, *valWarn, *btnWarn[2], *warnRow, *warnSeg[3];
// Lijnen in de grafiek: grenzen van Rijkswaterstaat (ondergrens + 4 bovengrenzen) of
// het eigen niveau, met een klein label.
constexpr int LEVEL_LINES = 5;
lv_obj_t *levelLine[LEVEL_LINES], *levelLbl[LEVEL_LINES];
lv_point_t levelPts[LEVEL_LINES][2];
int nightMode = NIGHT_OFF;
char nightInfo[64] = "";
bool allStations = false;  // ook meetpunten met alleen een meting
int warnMode = -1;     // -1 = grenzen van Rijkswaterstaat, 0 = uit, anders eigen niveau (cm NAP)
int customLevel = 200;  // laatst gekozen eigen niveau
int16_t rwsLevels[4] = {NO_LEVEL, NO_LEVEL, NO_LEVEL, NO_LEVEL};  // licht verhoogd, verhoogd, hoogwater, extreem
int16_t rwsLow = NO_LEVEL;  // ondergrens (verlaagde waterstand)
int activeLevel = 0;   // getoond niveau (geldig als hasActive)
bool hasActive = false;
bool activeLow = false;  // het water komt onder de ondergrens
int activeClass = -1;  // klasse van Rijkswaterstaat, of -1 voor een eigen niveau
const char *const CLASS_NAMES[4] = {"Licht verhoogd", "Verhoogde waterstand", "Hoogwater", "Extreem hoogwater"};
const uint32_t CLASS_COLORS[4] = {0xF6C04F, 0xFF9F43, 0xFF7A6B, 0xFF5A5A};
const uint32_t LOW_COLOR = 0xC084FC;  // paars: lichtblauw leek te veel op de meting
uint32_t warnColor() { return activeLow ? LOW_COLOR : activeClass >= 0 ? CLASS_COLORS[activeClass] : 0xFF7A6B; }
Exceedance warn;
double homeLat = 0, homeLon = 0;
bool pickerEnabled = false;
char selectedCode[48] = "";
char currentCode[48] = "";  // getoonde meetpunt (ook bij automatisch)
char stationNameBuf[64] = "";
bool stationFixed = false;
lv_obj_t *lblWifi = nullptr;  // ingesteld netwerk in de instellingen
lv_obj_t *settings, *valBack, *valAhead, *btnMinus[2], *btnPlus[2], *slBright;

// ---- Hulpfuncties ------------------------------------------------------------------
// Afstand met de komma of punt van de taal: "1,5" of "22"
void fmtKm(double km, char *buf, size_t len) {
  snprintf(buf, len, km < 10 ? "%.1f" : "%.0f", km);
  taal::decimaal(buf);
}

int valueAt(Series s, int slot) {
  if (slot < 0 || slot >= GRID_SLOTS) return NO_VALUE;
  return shown.values[s][slot];
}

int lastSlot() {
  if (shown.lastMeasurement == NO_VALUE) return -1;
  return (int)((shown.lastMeasurementTime - shown.gridStart + SLOT_SECONDS / 2) / SLOT_SECONDS);
}

// Gemeten waarde op of vlak bij (tot 20 minuten) een slot in het gemeten verleden, of
// NO_VALUE. Zo staat bij terugschuiven de meting in beeld, niet wat er destijds verwacht werd.
int measuredAt(int slot) {
  int last = lastSlot();
  if (last < 0 || slot > last) return NO_VALUE;
  int v = valueAt(METING, slot);
  for (int d = 1; d <= 2 && v == NO_VALUE; ++d) {
    v = valueAt(METING, slot - d);
    if (v == NO_VALUE && slot + d <= last) v = valueAt(METING, slot + d);
  }
  return v;
}

// Leeftijd van de meting: "40 min oud", "3 uur oud" of "2 dagen oud".
void fmtAge(char *buf, size_t len, long min) {
  if (min >= 48 * 60) snprintf(buf, len, L("%d dagen oud"), (int)(min / 1440));
  else if (min >= 120) snprintf(buf, len, L("%d uur oud"), (int)(min / 60));
  else snprintf(buf, len, L("%d min oud"), (int)min);
}

// "Data van vr 18 dec 01:30 · 3 uur oud"
void fmtStale(char *buf, size_t len, long min) {
  char age[24], hm[8];
  fmtAge(age, sizeof(age), min);
  fmtClock(shown.lastMeasurementTime, hm, sizeof(hm));
  struct tm d;
  localtime_r(&shown.lastMeasurementTime, &d);
  snprintf(buf, len, L("Data van %s %d %s %s · %s"), weekday(d.tm_wday), d.tm_mday, monthName(d.tm_mon), hm, age);
}

// ---- Statusregel -------------------------------------------------------------------
void renderStat() {
  char buf[96];
  uint32_t color = DIM;
  time_t now = clockNow;
  const long ageMin = shown.valid && shown.lastMeasurement != NO_VALUE ? (long)((now - shown.lastMeasurementTime) / 60) : 0;
  const bool stale = now > 1700000000 && ageMin > 25;
  // Lukt het ophalen niet, dan om en om de fout en hoe oud het getal is
  const bool ageTurn = stale && statusKind == Status::Error && lv_tick_get() / 6000 % 2;
  if (toastUntil && lv_tick_get() < toastUntil) {
    strlcpy(buf, toastText, sizeof(buf));
  } else if (ageTurn) {
    fmtStale(buf, sizeof(buf), ageMin);
    color = WARN;
  } else if (statusKind != Status::Info || !shown.valid || shown.lastMeasurement == NO_VALUE) {
    strlcpy(buf, statusText[0] ? statusText : (shown.valid ? L("geen actuele meting") : ""), sizeof(buf));
    color = statusKind == Status::Error ? ERR : statusKind == Status::Warning ? WARN : DIM;
  } else {
    // Tijd van de meting (of hoe oud die is), met daarachter een eventuele grensmelding.
    // De stand zelf staat al groot in beeld, dus geen "max"/"min" in de melding.
    char t[8];
    fmtClock(shown.lastMeasurementTime, t, sizeof(t));
    if (stale) {
      if (hasActive) fmtAge(buf, sizeof(buf), ageMin);  // kort: er komt nog een melding achter
      else fmtStale(buf, sizeof(buf), ageMin);
      color = WARN;
    } else if (hasActive) {
      strlcpy(buf, t, sizeof(buf));
    } else if (stationKm > 0) {
      char km[16];
      fmtKm(stationKm, km, sizeof(km));
      snprintf(buf, sizeof(buf), L("%s · %s km van %s"), t, km, placeName()[0] ? placeName() : L("je plaats"));
    } else {
      snprintf(buf, sizeof(buf), L("gemeten om %s"), t);
    }
    if (hasActive) {
      char lvl[12], what[32], when[24] = "";
      fmtSigned(lvl, sizeof(lvl), display(activeLevel));
      if (activeLow) strlcpy(what, L("Verlaagde waterstand"), sizeof(what));
      else if (activeClass >= 0) strlcpy(what, L(CLASS_NAMES[activeClass]), sizeof(what));
      else snprintf(what, sizeof(what), L("Boven %s"), lvl);
      if (!warn.active) {  // nog niet gehaald: wanneer wel (met de dag als dat niet vandaag is)
        char hm[16];
        fmtDayClock(warn.time, now > 1700000000 ? now : shown.fetchedAt, hm, sizeof(hm));
        snprintf(when, sizeof(when), L(" om %s"), hm);
      }
      size_t n = strlen(buf);
      snprintf(buf + n, sizeof(buf) - n, " %s %s%s", DOT, what, when);
      color = warnColor();
    }
  }
  lv_obj_set_style_text_color(lblStat, c(color), 0);
  lv_label_set_text(lblStat, buf);
}

// ---- Groot getal, trend en legenda --------------------------------------------------
// Zonder slepen: de laatste meting met trend. Na slepen: de stand op het tijdstip
// van de cursor (meting, anders verwachting, anders astronomisch), met dat tijdstip.
void renderValue() {
  char buf[24];
  int last = lastSlot();
  lv_obj_set_style_text_color(lblNum, c(TEXT), 0);
  if (!cursorLive && shown.valid) {
    Series src = METING;
    int v = measuredAt(cursorSlot);
    if (v == NO_VALUE) v = valueAt(src = VERWACHTING, cursorSlot);
    if (v == NO_VALUE) v = valueAt(src = ASTRONOMISCH, cursorSlot);
    char t[8];
    fmtClock(shown.gridStart + (time_t)cursorSlot * SLOT_SECONDS, t, sizeof(t));
    if (v == NO_VALUE) {
      lv_label_set_text(lblNum, MINUS);
      lv_label_set_text_fmt(lblTrend, L("geen data %s"), t);
      lv_obj_set_style_text_color(lblTrend, c(DIM), 0);
    } else {
      fmtSigned(buf, sizeof(buf), display(v));
      lv_label_set_text(lblNum, buf);
      const char *what = src == METING ? L("gemeten") : src == VERWACHTING ? L("verwacht") : L("astro");
      lv_label_set_text_fmt(lblTrend, "%s %s", what, t);
      lv_obj_set_style_text_color(lblTrend, c(src == METING ? MEAS : src == VERWACHTING ? FCST : LEG), 0);
      lv_obj_set_style_text_color(lblNum, c(src == METING ? MEAS : src == VERWACHTING ? FCST : LEG), 0);
    }
  } else if (!shown.valid || last < 0) {
    lv_label_set_text(lblNum, MINUS);
    lv_label_set_text(lblTrend, "");
  } else {
    fmtSigned(buf, sizeof(buf), display(shown.lastMeasurement));
    lv_label_set_text(lblNum, buf);
    int prev = valueAt(METING, last - SLOTS_PER_HOUR);
    if (prev != NO_VALUE) {
      int rate = shown.lastMeasurement - prev;  // cm per uur
      // De lettertypes hebben alleen pijl omhoog en omlaag (geen ->): bij 0 geen pijl
      if (rate == 0)
        lv_label_set_text(lblTrend, L("0 cm/u"));
      else
        lv_label_set_text_fmt(lblTrend, L("%s %d cm/u"), rate > 0 ? "\xE2\x86\x91" : "\xE2\x86\x93", rate < 0 ? -rate : rate);
      lv_obj_set_style_text_color(lblTrend, c(rate >= 0 ? UP : DOWN), 0);
    } else {
      lv_label_set_text(lblTrend, "");
    }
  }
  if (small) lv_obj_set_pos(bigRow, 6, 40);
  else if (wide) lv_obj_set_pos(bigRow, 20, 70);
  else lv_obj_align(bigRow, LV_ALIGN_TOP_MID, 0, 72);

  // Legenda met de waarden van nu, of van de cursor (verborgen zonder gegevens)
  if (shown.valid) lv_obj_clear_flag(legend, LV_OBJ_FLAG_HIDDEN);
  else lv_obj_add_flag(legend, LV_OBJ_FLAG_HIDDEN);
  // Live: hetzelfde tijdstip als het grote getal en de opzet (de laatste meting)
  int at = cursorLive ? (last >= 0 ? last : NOW_SLOT) : cursorSlot;
  int f = valueAt(VERWACHTING, at);
  int a = valueAt(ASTRONOMISCH, at);
  char v[16];
  if (f != NO_VALUE) fmtSigned(v, sizeof(v), display(f));
  else strlcpy(v, "?", sizeof(v));
  lv_label_set_text_fmt(lblFcst, L("Verwacht %s"), v);
  if (a != NO_VALUE) fmtSigned(v, sizeof(v), display(a));
  else strlcpy(v, "?", sizeof(v));
  lv_label_set_text_fmt(lblAstro, L("Astro %s"), v);
  // Reeksen die dit meetpunt niet levert niet in de legenda
  // Met de cursor in het gemeten verleden geen "Verwacht" (het getal is daar de meting),
  // en in de toekomst ook niet (het getal is daar al de verwachting).
  int mSlot = cursorLive ? last : cursorSlot;
  int m = cursorLive ? (last >= 0 ? shown.lastMeasurement : NO_VALUE) : measuredAt(cursorSlot);
  bool showFcst = shown.hasSeries(VERWACHTING) && cursorLive;
  lv_obj_t *items[2][2] = {{swFcst, lblFcst}, {swAstro, lblAstro}};
  for (int k = 0; k < 2; ++k)
    for (lv_obj_t *o : items[k]) {
      if (k == 0 ? showFcst : shown.hasSeries(ASTRONOMISCH)) lv_obj_clear_flag(o, LV_OBJ_FLAG_HIDDEN);
      else lv_obj_add_flag(o, LV_OBJ_FLAG_HIDDEN);
    }
  int aLast = valueAt(ASTRONOMISCH, mSlot);
  if (m != NO_VALUE && aLast != NO_VALUE) {
    fmtSigned(v, sizeof(v), m - aLast);
    lv_label_set_text_fmt(lblOpzet, L("opzet %s"), v);
  } else if (shown.valid && !shown.hasSeries(VERWACHTING) && !shown.hasSeries(ASTRONOMISCH)) {
    lv_label_set_text(lblOpzet, L("alleen meting, geen verwachting"));
  } else {
    lv_label_set_text(lblOpzet, "");
  }
}

// ---- Grafiek -------------------------------------------------------------------------
// "-12 uur", "+1,5 dag", "nu": tijd ten opzichte van nu voor de randen van de grafiek.
void fmtReach(double hours, char *buf, size_t len) {
  int h = (int)lround(hours);
  const char *sign = h < 0 ? MINUS : "+";
  if (h == 0) {
    strlcpy(buf, L("nu"), len);
  } else if (abs(h) < 24) {
    snprintf(buf, len, L("%s%d uur"), sign, abs(h));
  } else {
    int tenths = abs((int)lround(hours * 10 / 24));  // dagen in tienden
    if (tenths == 10) {
      snprintf(buf, len, L("%s1 dag"), sign);
    } else if (tenths % 10 == 0) {
      snprintf(buf, len, L("%s%d dagen"), sign, tenths / 10);
    } else {
      char d[16];
      snprintf(d, sizeof(d), "%d.%d", tenths / 10, tenths % 10);
      taal::decimaal(d);
      snprintf(buf, len, L("%s%s dag"), sign, d);
    }
  }
}

int yFor(int value) { return CH_B - (int)lround((double)(value - rangeLo) * CH_H / (rangeHi - rangeLo)); }

// Standaardvenster (uit hoursBack/hoursAhead) en de plek van de cursor daarin.
double cursorFrac() { return (double)hoursBack / (hoursBack + hoursAhead); }
void defaultView() {
  viewStart = -hoursBack;
  viewSpan = hoursBack + hoursAhead;
  viewCustom = false;
}
void clampView() {
  if (viewSpan < MIN_SPAN) viewSpan = MIN_SPAN;
  if (viewSpan > MAX_SPAN) viewSpan = MAX_SPAN;
  if (viewStart < -MAX_HOURS) viewStart = -MAX_HOURS;
  if (viewStart + viewSpan > FETCH_HOURS_AHEAD) viewStart = FETCH_HOURS_AHEAD - viewSpan;
}

// Lijn met label op `value` (cm NAP); dim = grens die (nog) niet gehaald wordt.
void showLevelLine(int i, int value, uint32_t color, bool dim, const char *text) {
  int y = yFor(value);
  lv_obj_set_style_line_color(levelLine[i], c(color), 0);
  lv_obj_set_style_line_opa(levelLine[i], dim ? LV_OPA_60 : LV_OPA_COVER, 0);
  levelPts[i][0] = {(lv_coord_t)CH_L, (lv_coord_t)y};
  levelPts[i][1] = {(lv_coord_t)CH_R, (lv_coord_t)y};
  lv_line_set_points(levelLine[i], levelPts[i], 2);
  lv_obj_clear_flag(levelLine[i], LV_OBJ_FLAG_HIDDEN);
  lv_obj_set_style_text_color(levelLbl[i], c(color), 0);
  lv_label_set_text(levelLbl[i], text);
  lv_obj_update_layout(levelLbl[i]);
  int h = lv_obj_get_height(levelLbl[i]);
  lv_obj_set_pos(levelLbl[i], CH_R - lv_obj_get_width(levelLbl[i]) - 4, y - h - 1 < CH_T ? y + 2 : y - h - 1);
  lv_obj_clear_flag(levelLbl[i], LV_OBJ_FLAG_HIDDEN);
}

void renderChart() {
  if (!viewCustom) defaultView();
  clampView();
  int first = NOW_SLOT + (int)lround(viewStart * SLOTS_PER_HOUR);
  int count = (int)lround(viewSpan * SLOTS_PER_HOUR) + 1;
  if (first < 0) first = 0;
  if (first + count > GRID_SLOTS) first = GRID_SLOTS - count;
  // Bij meer punten dan pixels tekent LVGL alleen verticale streepjes (zonder
  // onze opmaak); dan om de 20 minuten een punt nemen. Komt alleen voor op het
  // kleine scherm bij een groot venster.
  chartThin = count >= CH_W ? 2 : 1;
  if (chartThin == 2 && (count - 1) % 2) --count;  // laatste punt valt dan op een slot
  int points = (count - 1) / chartThin + 1;
  viewFirst = first;
  viewCount = count;
  nowIndex = NOW_SLOT - first;
  auto xFor = [&](int idx) { return CH_L + (int)lround((double)idx * CH_W / (count - 1)); };

  // Cursor: door de gebruiker geplaatst, of op een vaste plek in het venster (waar
  // "nu" in het standaardvenster staat)
  int ci;
  if (cursorSet) {
    ci = NOW_SLOT + (int)lround(cursorT * SLOTS_PER_HOUR) - first;
    if (ci < 0) ci = 0;
    if (ci > count - 1) ci = count - 1;
  } else {
    ci = (int)lround(cursorFrac() * (count - 1));
  }
  cursorSlot = first + ci;
  bool nearNow = cursorSlot >= NOW_SLOT - 1 && cursorSlot <= NOW_SLOT + 1;
  bool live = cursorSet ? nearNow : (!viewCustom || nearNow);
  if (live != cursorLive) {
    cursorLive = live;
  }
  if (!cursorLive) {
    int x = xFor(ci);
    cursorLinePts[0] = {(lv_coord_t)x, (lv_coord_t)(CH_T - 6)};
    cursorLinePts[1] = {(lv_coord_t)x, (lv_coord_t)CH_B};
    lv_line_set_points(cursorLine, cursorLinePts, 2);
    lv_obj_clear_flag(cursorLine, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_obj_add_flag(cursorLine, LV_OBJ_FLAG_HIDDEN);
  }
  if (viewCustom || cursorSet) lv_obj_clear_flag(btnNow, LV_OBJ_FLAG_HIDDEN);
  else lv_obj_add_flag(btnNow, LV_OBJ_FLAG_HIDDEN);

  // Bereik van de y-as: stappen van 50 cm (100 bij een groot bereik)
  int lo = INT16_MAX, hi = INT16_MIN;
  if (shown.valid) {
    for (int s = 0; s < SERIES_COUNT; ++s)
      for (int i = 0; i < count; ++i) {
        int v = shown.values[s][first + i];
        if (v == NO_VALUE) continue;
        if (v < lo) lo = v;
        if (v > hi) hi = v;
      }
  }
  if (lo > hi) {
    lo = -100;
    hi = 100;
  }
  // Een gehaalde grens en een eigen niveau altijd in beeld
  if (hasActive) {
    if (activeLevel > hi) hi = activeLevel;
    if (activeLevel < lo) lo = activeLevel;
  }
  if (isCustom(warnMode)) {
    if (warnMode > hi) hi = warnMode;
    if (warnMode < lo) lo = warnMode;
  }
  // Rasterlijnen op ronde getallen in de getoonde eenheid (NAP of ALAT)
  const int shift = alatShift();
  int step = rangeHold ? rangeStep : (hi - lo) > (small ? 150 : 250) ? 100 : 50;  // klein scherm: minder aslabels
  int newLo = (int)floor((lo + shift - 10) / (double)step) * step - shift;
  int newHi = (int)ceil((hi + shift + 10) / (double)step) * step - shift;
  if (rangeHold) {
    if (rangeLo < newLo) newLo = rangeLo;
    if (rangeHi > newHi) newHi = rangeHi;
    if ((newHi - newLo) / step > (small ? 6 : 12) && step < 100) {  // te veel rasterlijnen: grover
      step = 100;
      newLo = (int)floor((newLo + shift) / 100.0) * 100 - shift;
      newHi = (int)ceil((newHi + shift) / 100.0) * 100 - shift;
    }
  }
  rangeLo = newLo;
  rangeHi = newHi;
  rangeStep = step;
  int ticks = (rangeHi - rangeLo) / step + 1;

  lv_chart_set_point_count(chart, points);
  static int16_t thinned[SERIES_COUNT][GRID_SLOTS / 2 + 1];
  for (int s = 0; s < SERIES_COUNT; ++s) {
    if (chartThin == 1) {
      lv_chart_set_ext_y_array(chart, series[s], (lv_coord_t *)&shown.values[s][first]);
      continue;
    }
    for (int i = 0; i < points; ++i) thinned[s][i] = shown.values[s][first + i * chartThin];
    lv_chart_set_ext_y_array(chart, series[s], (lv_coord_t *)thinned[s]);
  }
  lv_chart_set_range(chart, LV_CHART_AXIS_PRIMARY_Y, rangeLo, rangeHi);

  // Grenslijnen: het eigen niveau, of de grenzen van Rijkswaterstaat die binnen het
  // bereik vallen (de gehaalde grens is er altijd bij).
  int nLines = 0;
  char txt[40], v[12];
  auto inRange = [&](int lv) { return lv != NO_LEVEL && lv > rangeLo && lv < rangeHi; };
  if (isCustom(warnMode)) {
    fmtSigned(v, sizeof(v), display(warnMode));
    snprintf(txt, sizeof(txt), L("alarm %s"), v);
    showLevelLine(nLines++, warnMode, hasActive ? warnColor() : WARN, !hasActive, txt);
  } else if (warnMode == WARN_RWS) {
    static const char *const SHORT[4] = {"licht verhoogd", "verhoogd", "hoogwater", "extreem"};
    for (int k = 0; k < 4 && nLines < LEVEL_LINES; ++k) {
      if (!inRange(rwsLevels[k])) continue;
      fmtSigned(v, sizeof(v), display(rwsLevels[k]));
      snprintf(txt, sizeof(txt), "%s %s", L(SHORT[k]), v);
      bool on = hasActive && !activeLow && activeClass == k;
      showLevelLine(nLines++, rwsLevels[k], CLASS_COLORS[k], !on, txt);
    }
    if (inRange(rwsLow) && nLines < LEVEL_LINES) {
      fmtSigned(v, sizeof(v), display(rwsLow));
      snprintf(txt, sizeof(txt), L("verlaagd %s"), v);
      showLevelLine(nLines++, rwsLow, LOW_COLOR, !(hasActive && activeLow), txt);
    }
  }
  for (int i = nLines; i < LEVEL_LINES; ++i) {
    lv_obj_add_flag(levelLine[i], LV_OBJ_FLAG_HIDDEN);
    lv_obj_add_flag(levelLbl[i], LV_OBJ_FLAG_HIDDEN);
  }
  lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_Y, 8, 0, ticks, 1, true, 60);
  lv_chart_set_div_line_count(chart, ticks, 0);
  lv_chart_refresh(chart);

  // Toekomst iets lichter, stippellijn op "nu" (als nu in beeld is)
  int nowX = nowIndex < 0 ? CH_L : nowIndex > count - 1 ? CH_R : xFor(nowIndex);
  if (nowX < CH_R) {
    lv_obj_set_pos(futureBg, nowX, CH_T);
    lv_obj_set_size(futureBg, CH_R - nowX, CH_H);
    lv_obj_clear_flag(futureBg, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_obj_add_flag(futureBg, LV_OBJ_FLAG_HIDDEN);
  }
  if (nowIndex >= 0 && nowIndex <= count - 1) {
    nowLinePts[0] = {(lv_coord_t)nowX, (lv_coord_t)(CH_T - 6)};
    nowLinePts[1] = {(lv_coord_t)nowX, (lv_coord_t)CH_B};
    lv_line_set_points(nowLine, nowLinePts, 2);
    lv_obj_clear_flag(nowLine, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_obj_add_flag(nowLine, LV_OBJ_FLAG_HIDDEN);
  }

  // Punt op de laatste meting, of op de cursor na slepen
  int dotSlot = lastSlot(), dotVal = shown.lastMeasurement;
  if (!cursorLive) {
    dotSlot = cursorSlot;
    dotVal = measuredAt(cursorSlot);
    if (dotVal == NO_VALUE) dotVal = valueAt(VERWACHTING, cursorSlot);
    if (dotVal == NO_VALUE) dotVal = valueAt(ASTRONOMISCH, cursorSlot);
  }
  if (shown.valid && dotSlot >= first && dotSlot < first + count && dotVal != NO_VALUE) {
    int x = xFor(dotSlot - first), y = yFor(dotVal);
    lv_obj_set_pos(dotHalo, x - 9, y - 9);
    lv_obj_set_pos(dotCore, x - 5, y - 5);
    lv_obj_clear_flag(dotHalo, LV_OBJ_FLAG_HIDDEN);
    lv_obj_clear_flag(dotCore, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_obj_add_flag(dotHalo, LV_OBJ_FLAG_HIDDEN);
    lv_obj_add_flag(dotCore, LV_OBJ_FLAG_HIDDEN);
  }

  // Uurlabels onder de grafiek
  int span = (int)lround(viewSpan);
  int hourStep = span <= 4 ? 1 : span <= 10 ? 2 : span <= 16 ? 3 : span <= 24 ? 4 : span <= 36 ? 6 : 8;
  if (wide || small) {  // een label per ongeveer 64 (klein: 50) pixels
    const int steps[] = {1, 2, 3, 4, 6, 8, 12};
    for (int st : steps) {
      hourStep = st;
      if (span / st <= CH_W / (small ? 50 : 64)) break;
    }
  }
  // Schaal aan de zijkanten: hoe ver de grafiek terug en vooruit reikt
  int edgeRoom[2];
  for (int k = 0; k < 2; ++k) {
    char txt[24];
    fmtReach(k == 0 ? viewStart : viewStart + viewSpan, txt, sizeof(txt));
    lv_label_set_text(edgeLbl[k], txt);
    lv_obj_update_layout(edgeLbl[k]);
    int w = lv_obj_get_width(edgeLbl[k]);
    lv_obj_set_pos(edgeLbl[k], k == 0 ? CH_L - 4 : CH_R - w + 4, CH_B + hourDy);
    edgeRoom[k] = w + 22;  // geen uurlabel er vlak naast
  }
  time_t start = shown.gridStart + (time_t)first * SLOT_SECONDS;
  time_t end = start + (time_t)(count - 1) * SLOT_SECONDS;
  int n = 0;
  if (shown.valid) {
    for (time_t t = (start / 3600 + 1) * 3600; t <= end && n < MAX_HOUR_LABELS; t += 3600) {
      struct tm tmv;
      localtime_r(&t, &tmv);
      if (tmv.tm_hour % hourStep) continue;
      int x = CH_L + (int)lround((double)(t - start) * CH_W / (end - start));
      if (x < CH_L + edgeRoom[0] || x > CH_R - edgeRoom[1]) continue;
      lv_label_set_text_fmt(hourLbl[n], "%02d:00", tmv.tm_hour);
      lv_obj_update_layout(hourLbl[n]);
      lv_obj_set_pos(hourLbl[n], x - lv_obj_get_width(hourLbl[n]) / 2, CH_B + hourDy);
      lv_obj_set_pos(hourTick[n], x, CH_B);
      lv_obj_clear_flag(hourLbl[n], LV_OBJ_FLAG_HIDDEN);
      lv_obj_clear_flag(hourTick[n], LV_OBJ_FLAG_HIDDEN);
      ++n;
    }
  }
  for (; n < MAX_HOUR_LABELS; ++n) {
    lv_obj_add_flag(hourLbl[n], LV_OBJ_FLAG_HIDDEN);
    lv_obj_add_flag(hourTick[n], LV_OBJ_FLAG_HIDDEN);
  }
}

// Opmaak per lijnstuk, rasterlijnen en aslabels
void onChartDraw(lv_event_t *e) {
  lv_obj_draw_part_dsc_t *dsc = lv_event_get_draw_part_dsc(e);
  lv_obj_t *obj = lv_event_get_target(e);

  if (dsc->part == LV_PART_ITEMS && dsc->type == LV_CHART_DRAW_PART_LINE_AND_POINT && dsc->line_dsc) {
    lv_chart_series_t *ser = (lv_chart_series_t *)dsc->sub_part_ptr;
    lv_draw_line_dsc_t *ld = dsc->line_dsc;
    ld->opa = LV_OPA_COVER;
    ld->round_start = 1;
    ld->round_end = 1;
    int levelY = hasActive ? yFor(activeLevel) : 0;
    bool beyond = hasActive && dsc->p1 && dsc->p2 &&
                  (activeLow ? LV_MAX(dsc->p1->y, dsc->p2->y) > levelY : LV_MIN(dsc->p1->y, dsc->p2->y) < levelY);
    // De lijnopmaak wordt per lijnstuk hergebruikt: kleur dus altijd zetten. Voorbij een
    // grens houden de lijnen hun eigen kleur (zo blijft zichtbaar welke lijn het is); het
    // vlak tussen de lijn en de grens kleurt in de kleur van die grens.
    ld->color = ser->color;
    bool future = (int)dsc->id * chartThin >= nowIndex;
    if (beyond && dsc->p2->x > dsc->p1->x &&
        (ser == series[METING] || (ser == series[VERWACHTING] && future))) {
      lv_draw_mask_line_param_t lineMask;
      lv_draw_mask_line_points_init(&lineMask, dsc->p1->x, dsc->p1->y, dsc->p2->x, dsc->p2->y,
                                    activeLow ? LV_DRAW_MASK_LINE_SIDE_TOP : LV_DRAW_MASK_LINE_SIDE_BOTTOM);
      int16_t lineId = lv_draw_mask_add(&lineMask, nullptr);
      lv_draw_rect_dsc_t rd;
      lv_draw_rect_dsc_init(&rd);
      rd.bg_opa = 115;  // ongeveer 45%
      rd.bg_color = c(warnColor());
      lv_area_t a;
      a.x1 = dsc->p1->x;
      a.x2 = dsc->p2->x - 1;
      a.y1 = activeLow ? levelY : LV_MIN(dsc->p1->y, dsc->p2->y);
      a.y2 = activeLow ? LV_MAX(dsc->p1->y, dsc->p2->y) : levelY - 1;
      if (a.y2 >= a.y1) lv_draw_rect(dsc->draw_ctx, &rd, &a);
      lv_draw_mask_free_param(&lineMask);
      lv_draw_mask_remove_id(lineId);
    }
    if (ser == series[METING]) {
      ld->width = 4;
      // Vervaagd vlak onder de meting
      if (dsc->p1 && dsc->p2 && dsc->p2->x > dsc->p1->x) {
        lv_draw_mask_line_param_t lineMask;
        lv_draw_mask_line_points_init(&lineMask, dsc->p1->x, dsc->p1->y, dsc->p2->x, dsc->p2->y,
                                      LV_DRAW_MASK_LINE_SIDE_BOTTOM);
        int16_t lineId = lv_draw_mask_add(&lineMask, nullptr);
        lv_draw_mask_fade_param_t fadeMask;
        lv_draw_mask_fade_init(&fadeMask, &obj->coords, LV_OPA_COVER, obj->coords.y1, LV_OPA_TRANSP,
                               obj->coords.y2);
        int16_t fadeId = lv_draw_mask_add(&fadeMask, nullptr);
        lv_draw_rect_dsc_t rd;
        lv_draw_rect_dsc_init(&rd);
        rd.bg_opa = 90;  // ongeveer 35%
        rd.bg_color = c(MEAS);
        lv_area_t a;
        a.x1 = dsc->p1->x;
        a.x2 = dsc->p2->x - 1;
        a.y1 = LV_MIN(dsc->p1->y, dsc->p2->y);
        a.y2 = obj->coords.y2;
        lv_draw_rect(dsc->draw_ctx, &rd, &a);
        lv_draw_mask_free_param(&lineMask);
        lv_draw_mask_free_param(&fadeMask);
        lv_draw_mask_remove_id(lineId);
        lv_draw_mask_remove_id(fadeId);
      }
    } else if (ser == series[VERWACHTING]) {
      ld->width = 2;  // half zo dik als de meting: niet alleen aan de kleur te zien
      ld->opa = future ? LV_OPA_COVER : 90;
    } else {
      // Astronomisch gestreept: om de 5 pixels een stuk overslaan, of bij ver
      // uit elkaar liggende punten (breed scherm, kort venster) om het andere lijnstuk.
      ld->width = 2;
      ld->round_start = 0;
      ld->round_end = 0;
      if (dsc->p1 && dsc->p2) {
        bool gap = dsc->p2->x - dsc->p1->x >= 6 ? dsc->id % 2 : ((dsc->p1->x - obj->coords.x1) / 5) % 2;
        if (gap) ld->opa = LV_OPA_TRANSP;
      }
    }
    return;
  }

  if (dsc->part == LV_PART_MAIN && dsc->type == LV_CHART_DRAW_PART_DIV_LINE_HOR && dsc->line_dsc) {
    int cnt = ((lv_chart_t *)obj)->hdiv_cnt;
    int value = rangeHi - (int)dsc->id * (rangeHi - rangeLo) / (cnt > 1 ? cnt - 1 : 1);
    dsc->line_dsc->color = c(display(value) == 0 ? ZERO : GRID);
    dsc->line_dsc->width = 1;
    return;
  }

  if (dsc->part == LV_PART_TICKS && dsc->type == LV_CHART_DRAW_PART_TICK_LABEL && dsc->text) {
    fmtSigned(dsc->text, dsc->text_length, display(dsc->value));
  }
}

// ---- Wind, watertemperatuur en afvoer --------------------------------------------------
void fmtThousands(char *buf, size_t len, float v) {
  long n = lroundf(v);
  if (n >= 1000) snprintf(buf, len, taal::huidig() == taal::EN ? "%ld,%03ld" : "%ld.%03ld", n / 1000, n % 1000);
  else snprintf(buf, len, "%ld", n);
}

// "6,2" of "−0,4"
void fmtTemp(char *buf, size_t len, float v) {
  int tenths = abs((int)lroundf(v * 10));
  snprintf(buf, len, "%s%d.%d", v < 0 && tenths ? MINUS : "", tenths / 10, tenths % 10);
  taal::decimaal(buf);
}

// "6,2 °C · Rijn 1.110↑ · Maas 230": watertemperatuur en afvoer in m³/s, met een pijl
// als de afvoer de komende 24 uur meer dan 5% stijgt of daalt.
bool waterText(char *buf, size_t len) {
  buf[0] = 0;
  if (!shownExtra.valid) return false;
  const char *sep = wide ? "  ·  " : " · ";
  size_t n = 0;
  if (shownExtra.hasTemp && (extraParts & EXTRA_TEMP)) {
    char t[16];
    fmtTemp(t, sizeof(t), shownExtra.temp);
    n += snprintf(buf + n, len - n, "%s °C", t);
  }
  static const char *const NAMES[RIVERS] = {"Rijn", "Maas"};
  for (int r = 0; r < RIVERS && n < len; ++r) {
    if (!shownExtra.hasFlow[r] || !(extraParts & EXTRA_FLOW)) continue;
    char q[16];
    fmtThousands(q, sizeof(q), shownExtra.flow[r]);
    // Pijl: stijgt of daalt de afvoer de komende 24 uur meer dan 5%?
    const char *arrow = "";
    float now = shownExtra.flow[r], later = shownExtra.flow24[r];
    if (later >= 0 && now > 0) {
      float rel = (later - now) / now;
      // Het lettertype heeft alleen pijlen omhoog en omlaag; gelijk = geen pijl
      arrow = rel > 0.05f ? "↑" : rel < -0.05f ? "↓" : "";
    }
    n += snprintf(buf + n, len - n, "%s#6F8494 %s# %s%s", n ? sep : "", L(NAMES[r]), q, arrow);
  }
  return n > 0;
}

// "ZW 4 Bft" of, bij duidelijk zwaardere stoten, "ZW 4 Bft, stoten 6"
void fmtWind(char *buf, size_t len, const WindHour &w) {
  int b = wind::beaufort(w.speed);
  if (b == 0) {
    strlcpy(buf, L("windstil"), len);
    return;
  }
  int n = snprintf(buf, len, L("%s %d Bft"), L(wind::compass(w.from)), b);
  if (wind::gustsMatter(w) && n < (int)len) snprintf(buf + n, len - n, L(", stoten %d"), wind::beaufort(w.gust));
}

bool windText(char *buf, size_t len) {
  if (!shownExtra.valid || !shownExtra.wind.valid || !(extraParts & EXTRA_WIND)) return false;
  char w[48];
  fmtWind(w, sizeof(w), shownExtra.wind.now);
  snprintf(buf, len, "#6F8494 %s# %s", L("Wind"), w);
  return true;
}

// Zet de regels onder hoog- en laagwater neer: rond en klein een regel, breed twee. Zijn er
// meer, dan wisselen ze elkaar af (de agger blijft op het brede scherm staan).
void renderSubLine() {
  lv_obj_t *lines[SUB_LINES] = {lblAgger, lblExtra, lblWind};
  int present[SUB_LINES], n = 0;
  for (int i = 0; i < SUB_LINES; ++i) {
    lv_obj_add_flag(lines[i], LV_OBJ_FLAG_HIDDEN);
    if (hasSub[i]) present[n++] = i;
  }
  const int slots = wide ? 2 : 1;
  const int fixed = n > slots ? slots - 1 : 0;
  for (int k = 0; k < slots && k < n; ++k) {
    int i = n <= slots || k < fixed ? k : fixed + subTurn % (n - fixed);
    lv_obj_t *o = lines[present[i]];
    if (small) lv_obj_align(o, LV_ALIGN_TOP_RIGHT, -10, subY);
    else if (wide) lv_obj_align(o, LV_ALIGN_TOP_RIGHT, -24, subY + k * 26);
    else lv_obj_align(o, LV_ALIGN_TOP_MID, 0, subY);
    lv_obj_clear_flag(o, LV_OBJ_FLAG_HIDDEN);
  }
}
bool subRotates() { return hasSub[0] + hasSub[1] + hasSub[2] > (wide ? 2 : 1); }

// ---- Hoog- en laagwater ---------------------------------------------------------------
void renderTides() {
  char text[160];
  hasSub[SUB_WATER] = shown.valid && waterText(text, sizeof(text));
  if (hasSub[SUB_WATER]) lv_label_set_text(lblExtra, text);
  hasSub[SUB_WIND] = shown.valid && windText(text, sizeof(text));
  if (hasSub[SUB_WIND]) lv_label_set_text(lblWind, text);
  if (!shown.valid) {
    lv_label_set_text(lblExt, "");
    hasSub[SUB_AGGER] = false;
    renderSubLine();
    return;
  }
  const time_t now = clockNow > shown.fetchedAt ? clockNow : shown.fetchedAt;
  TideInfo ti = shownTides(shown, now);
  // HW en LW in de kleur van de lijn waar ze uit komen: oranje = verwachting, grijs = astronomisch
  const unsigned color = ti.expected ? FCST : ASTRO;
  char hw[56] = "", lw[56] = "", t[16], v[12];
  auto part = [&](char *buf, size_t len, const char *what, const Tide &x) {
    if (!x.valid) return;
    fmtDayClock(x.time, now, t, sizeof(t));
    fmtSigned(v, sizeof(v), display(x.value));
    snprintf(buf, len, "#%06X %s# %s %s", color, L(what), t, v);
  };
  part(hw, sizeof(hw), "HW", ti.hw);
  part(lw, sizeof(lw), "LW", ti.lw);
  // Klein: onder elkaar, rechts naast het getal
  const char *sep = !hw[0] || !lw[0] ? "" : small ? "\n" : "  ·  ";
  char line[128], tagged[160];
  snprintf(line, sizeof(line), "%s%s%s", hw, sep, lw);
  const char *tag = ti.expected ? L("verwacht") : L("astronomisch");
  snprintf(tagged, sizeof(tagged), "#%06X %s#%s%s", color, tag, small ? "\n" : "  ", line);

  // Ruimte: breed en klein tot naast het grote getal, rond tot de rand
  lv_obj_update_layout(bigRow);
  const int room = wide ? SCR_W - 24 - 16 - lv_obj_get_x2(bigRow) : small ? SCR_W - 10 - 6 - lv_obj_get_x2(bigRow) : 330;
  auto fits = [&](const char *s, const lv_font_t *f) {
    lv_point_t size;
    lv_txt_get_size(&size, s, f, 0, 0, LV_COORD_MAX, LV_TEXT_FLAG_RECOLOR);
    return size.x <= room;
  };
  // Zo groot mogelijk; het woord "verwacht" of "astronomisch" staat erbij als het past
  const lv_font_t *fonts[3] = {fExt, fLegend, fSmall};
  const lv_font_t *font = fSmall;
  for (const lv_font_t *f : fonts)
    if (fits(line, f)) {
      font = f;
      break;
    }
  const bool any = hw[0] || lw[0];
  const bool withTag = any && !small && !wide && fits(tagged, font);
  lv_obj_set_style_text_font(lblExt, font, 0);
  lv_label_set_text(lblExt, withTag ? tagged : line);
  if (any && wide) {
    lv_label_set_text(lblSource, tag);
    lv_obj_set_style_text_color(lblSource, c(color), 0);
    lv_obj_clear_flag(lblSource, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_obj_add_flag(lblSource, LV_OBJ_FLAG_HIDDEN);
  }

  hasSub[SUB_AGGER] = ti.agger && ti.lw2.valid;
  if (hasSub[SUB_AGGER]) {
    fmtDayClock(ti.lw2.time, now, t, sizeof(t));
    fmtSigned(v, sizeof(v), display(ti.lw2.value));
    const bool second = ti.lw2.time > ti.lw.time;
    if (small) lv_label_set_text_fmt(lblAgger, second ? L("agger · 2e %s") : L("agger · 1e was %s"), t);
    else lv_label_set_text_fmt(lblAgger, second ? L("agger · 2e laagwater %s %s") : L("agger · 1e laagwater was %s %s"), t, v);
  }
  const int subs = hasSub[SUB_AGGER] + hasSub[SUB_WATER] + hasSub[SUB_WIND];
  if (small) {
    lv_obj_align(lblExt, LV_ALIGN_TOP_RIGHT, -10, 44);
    subY = 82;
  } else if (wide) {
    lv_obj_align(lblSource, LV_ALIGN_TOP_RIGHT, -24, subs >= 2 ? 56 : 64);
    int y = subs >= 2 ? 78 : 86;
    lv_obj_align(lblExt, LV_ALIGN_TOP_RIGHT, -24, y);
    subY = y + 30;
  } else {
    lv_obj_align(lblExt, LV_ALIGN_TOP_MID, 0, subs ? 394 : 402);
    subY = 415;
  }
  renderSubLine();
}

// Springtij, doodtij of geen van beide vandaag: uit het getij van het meetpunt, en zolang dat er
// niet is (of niet bestaat) volgens de maan.
bool tideKnown(time_t now) {
  return tide->valid && tide->covers(now) && (tide->next(getij::SPRING, 0) >= 0 || tide->next(getij::NEAP, 0) >= 0);
}
int springNeapToday(time_t now) {
  return tideKnown(now) ? tide->kind[tide->dayOf(now)] : springNeap(now);
}

// ---- Maan ---------------------------------------------------------------------------------
// Hoogste niveau dat de meting of de verwachting haalt.
void evalWarning() {
  warn = Exceedance();
  hasActive = false;
  activeLow = false;
  activeLevel = 0;
  activeClass = -1;
  if (isCustom(warnMode)) {
    Exceedance e = checkLevel(shown, warnMode);
    if (e.active || e.expected) {
      warn = e;
      activeLevel = warnMode;
      hasActive = true;
    }
  } else if (warnMode == WARN_RWS) {
    for (int k = 3; k >= 0; --k) {
      if (rwsLevels[k] == NO_LEVEL) continue;
      Exceedance e = checkLevel(shown, rwsLevels[k]);
      if (e.active || e.expected) {
        warn = e;
        activeLevel = rwsLevels[k];
        activeClass = k;
        hasActive = true;
        break;
      }
    }
    if (!hasActive && rwsLow != NO_LEVEL) {
      Exceedance e = checkBelow(shown, rwsLow);
      if (e.active || e.expected) {
        warn = e;
        activeLevel = rwsLow;
        activeLow = true;
        hasActive = true;
      }
    }
  }
}

void refreshWarning() {
  evalWarning();
  renderChart();
  renderStat();
}

void drawMoon(lv_obj_t *canvas, int size, double phase) {
  const lv_color_t lit = c(0xF2E8C9), dark = c(0x22313B), bg = c(BG);
  const float r = size / 2.0f;
  const float k = cosf(2.0f * (float)M_PI * (float)phase);
  const float rim = fmaxf(1.5f, r * 0.08f);
  for (int y = 0; y < size; ++y) {
    float dy = y + 0.5f - r;
    for (int x = 0; x < size; ++x) {
      float dx = x + 0.5f - r;
      lv_color_t col = bg;
      if (dx * dx + dy * dy <= r * r) {
        float w = sqrtf(r * r - dy * dy);
        // Wassend: rechts verlicht; afnemend: links verlicht (noordelijk halfrond)
        bool isLit = phase < 0.5 ? dx >= w * k : dx <= -w * k;
        col = isLit ? lit : dark;
        // Lichte rand, zodat ook een (bijna) nieuwe maan als maan herkenbaar is
        if (dx * dx + dy * dy >= (r - rim) * (r - rim)) col = lv_color_mix(lit, col, LV_OPA_50);
      }
      lv_canvas_set_px_color(canvas, x, y, col);
    }
  }
}

void renderMoon(time_t now) {
  double phase = moonPhase(now);
  drawMoon(moonCanvas, moonSize, phase);
  if (small) return;  // geen tekst naast de kleine maan; tik voor alles over zon en maan
  int sn = springNeapToday(now);
  // Breed: "nieuwe maan", "volle maan" of "wassend 34%", met springtij of doodtij eronder. Rond:
  // twee korte regels, want links onder de maan is weinig ruimte tot de rand.
  const char *name = astro::phaseName(phase);
  const char *tij = sn > 0 ? L("springtij") : sn < 0 ? L("doodtij") : "";
  const int pct = (int)lround(moonIllumination(phase) * 100);
  const char *growing = phase < 0.5 ? L("wassend") : L("afnemend");
  const bool isNew = strcmp(name, "Nieuwe maan") == 0, isFull = strcmp(name, "Volle maan") == 0;
  if (wide) {
    if (isNew || isFull) lv_label_set_text_fmt(lblMoon, "%s%s%s", isNew ? L("nieuwe maan") : L("volle maan"), *tij ? "\n" : "", tij);
    else lv_label_set_text_fmt(lblMoon, "%s %d%%%s%s", growing, pct, *tij ? "\n" : "", tij);
  } else if (isNew || isFull) {
    lv_label_set_text_fmt(lblMoon, "%s\n%s", isNew ? L("nieuw") : L("vol"), *tij ? tij : L("maan"));
  } else {
    lv_label_set_text_fmt(lblMoon, "%d%%\n%s", pct, *tij ? tij : growing);
  }
  if (wide) lv_obj_align_to(lblMoon, moonCanvas, LV_ALIGN_OUT_RIGHT_MID, 8, 0);
  else lv_obj_align_to(lblMoon, moonCanvas, LV_ALIGN_OUT_BOTTOM_MID, 0, 2);
}

// ---- Zon en maan (tik op de maan) ----------------------------------------------------------
lv_obj_t *moonScreen = nullptr;
lv_color_t *bigMoonBuf = nullptr;
constexpr int BIG_MOON = 96;

void onCloseMoon(lv_event_t *) {
  if (moonScreen) lv_obj_del(moonScreen);
  moonScreen = nullptr;
  if (bigMoonBuf) lv_mem_free(bigMoonBuf);
  bigMoonBuf = nullptr;
}

// Dagen tot het volgende moment waarop `target` (fase 0-1) bereikt wordt.
double daysUntil(double phase, double target) {
  double d = target - phase;
  if (d < 0) d += 1;
  return d * 29.530588853;
}

// "Zon  op 08:27  onder 16:33", gecentreerd. Met span: "Schemering  07:58 tot 17:12"
// (van eerste licht tot donker).
void timeRow(lv_obj_t *parent, int y, const char *what, astro::RiseSet rs, bool span = false) {
  char r[8] = "\xE2\x80\x93", st[8] = "\xE2\x80\x93";  // en-dash als het die dag niet gebeurt
  if (rs.rise) fmtClock(rs.rise, r, sizeof(r));
  if (rs.set) fmtClock(rs.set, st, sizeof(st));
  lv_obj_t *l = label(parent, &font_sb16, TEXT);
  lv_label_set_recolor(l, true);
  if (span) lv_label_set_text_fmt(l, L("#9FB2C0 %s#   %s #6F8494 tot# %s"), what, r, st);
  else lv_label_set_text_fmt(l, L("#9FB2C0 %s#   #6F8494 op# %s   #6F8494 onder# %s"), what, r, st);
  lv_obj_align(l, LV_ALIGN_TOP_MID, 0, y);
}

// Plaatsen op het scherm "Zon en maan": op het ronde (en brede) scherm in een
// vak van 480x480, op het kleine scherm compacter op 320x240.
struct MoonLayout {
  int page, title, sunY, moonY, civY, nauY;
  int bigX, bigY, big;        // grote maan
  int txtX, txtW, nameY, pctY;  // naam en percentage onder de maan
  int clkX, clkY, clk;        // getijklok
  int stateX, stateY, daysY;  // springtij/doodtij onder de klok (x = midden)
  int dot1X, dot1Y, dot2X, dot2Y;
  int hintY;
};
// civY/nauY: burgerlijke en nautische schemering (-1 = niet tonen).
const MoonLayout MOON_BIG = {480, 34, 66, 88, 110, 132, 96, 184, 96, 54, 180, 292, 314, 262, 176, 132,
                             328, 336, 358, 160, 404, 262, 404, 418};
const MoonLayout MOON_SMALL = {0, -1, 2, 22, 42, -1, 46, 72, 64, 0, 160, 140, 160, 186, 80, 92,
                               232, 190, 208, 20, 196, 20, 216, 221};

void onOpenMoon(lv_event_t *) {
  if (moonScreen) return;
  time_t now = clockNow ? clockNow : time(nullptr);
  double phase = moonPhase(now);
  const MoonLayout &K = small ? MOON_SMALL : MOON_BIG;

  moonScreen = lv_obj_create(lv_scr_act());
  lv_obj_remove_style_all(moonScreen);
  lv_obj_set_size(moonScreen, SCR_W, SCR_H);
  lv_obj_set_style_bg_color(moonScreen, c(BG), 0);
  lv_obj_set_style_bg_opa(moonScreen, LV_OPA_COVER, 0);
  lv_obj_clear_flag(moonScreen, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_add_flag(moonScreen, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_add_event_cb(moonScreen, onCloseMoon, LV_EVENT_CLICKED, nullptr);  // tik ergens: terug
  // Inhoud in een vak van 480x480 in het midden (op het ronde scherm het hele
  // scherm); op het kleine scherm het hele scherm.
  lv_obj_t *page = box(moonScreen);
  lv_obj_set_size(page, K.page ? K.page : SCR_W, K.page ? K.page : SCR_H);
  lv_obj_center(page);
  if (K.title >= 0) lv_obj_align(label(page, &font_b22, TEXT, L("Zon en maan")), LV_ALIGN_TOP_MID, 0, K.title);

  // Op- en ondergang (alleen met een bekende locatie)
  astro::RiseSet sun = astro::sun(now, homeLat, homeLon);
  astro::RiseSet mn = astro::moon(now, homeLat, homeLon);
  timeRow(page, K.sunY, L("Zon"), sun);
  timeRow(page, K.moonY, L("Maan"), mn);
  // Schemering: zon 6 (burgerlijk) of 12 graden (nautisch) onder de horizon. Op het
  // kleine scherm alleen de burgerlijke.
  if (K.civY >= 0) timeRow(page, K.civY, small ? L("Schemering") : L("Burgerlijke schemering"),
                           astro::twilight(now, homeLat, homeLon, 6), true);
  if (K.nauY >= 0) timeRow(page, K.nauY, L("Nautische schemering"), astro::twilight(now, homeLat, homeLon, 12), true);

  // Maanfase groot, met naam en percentage
  bigMoonBuf = (lv_color_t *)lv_mem_alloc(K.big * K.big * sizeof(lv_color_t));
  if (bigMoonBuf) {
    lv_obj_t *cv = lv_canvas_create(page);
    lv_canvas_set_buffer(cv, bigMoonBuf, K.big, K.big, LV_IMG_CF_TRUE_COLOR);
    lv_obj_set_pos(cv, K.bigX, K.bigY);
    drawMoon(cv, K.big, phase);
  }
  lv_obj_t *pn = label(page, &font_sb16, TEXT, L(astro::phaseName(phase)));
  lv_obj_set_width(pn, K.txtW);
  lv_obj_set_style_text_align(pn, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_pos(pn, K.txtX, K.nameY);
  lv_obj_t *pc = label(page, &font_m14, DIM);
  lv_label_set_text_fmt(pc, L("%d%% verlicht"), (int)lround(moonIllumination(phase) * 100));
  lv_obj_set_width(pc, K.txtW);
  lv_obj_set_style_text_align(pc, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_pos(pc, K.txtX, K.pctY);

  // Getijklok: wijzer op de maanfase; nieuwe maan boven, volle maan onder.
  // Gekleurde stukken: springtij (1-4 dagen na nieuwe/volle maan) en doodtij
  // (1-4 dagen na een kwartier).
  const int CLK = K.clk;
  lv_obj_t *meter = lv_meter_create(page);
  lv_obj_remove_style_all(meter);
  lv_obj_set_size(meter, CLK, CLK);
  lv_obj_set_pos(meter, K.clkX, K.clkY);
  lv_obj_clear_flag(meter, LV_OBJ_FLAG_CLICKABLE);
  lv_meter_scale_t *sc = lv_meter_add_scale(meter);
  lv_meter_set_scale_range(meter, sc, 0, 360, 360, 270);
  lv_meter_set_scale_ticks(meter, sc, 29, 2, small ? 4 : 6, c(ZERO));
  const double perDay = 360.0 / 29.530588853;
  for (int k = 0; k < 4; ++k) {
    bool spring = k % 2 == 0;
    lv_meter_indicator_t *arc = lv_meter_add_arc(meter, sc, small ? 5 : 6, c(spring ? MEAS : ASTRO), 0);
    int a0 = (int)lround(k * 90 + perDay), a1 = (int)lround(k * 90 + 4 * perDay);
    lv_meter_set_indicator_start_value(meter, arc, a0);
    lv_meter_set_indicator_end_value(meter, arc, a1);
  }
  lv_meter_indicator_t *needle = lv_meter_add_needle_line(meter, sc, 3, c(TEXT), small ? -10 : -14);
  lv_meter_set_indicator_value(meter, needle, (int)lround(phase * 360));
  lv_obj_set_style_bg_color(meter, c(TEXT), LV_PART_INDICATOR);  // middelpunt
  lv_obj_set_style_bg_opa(meter, LV_OPA_COVER, LV_PART_INDICATOR);
  lv_obj_set_style_size(meter, small ? 8 : 10, LV_PART_INDICATOR);
  lv_obj_set_style_radius(meter, LV_RADIUS_CIRCLE, LV_PART_INDICATOR);
  lv_obj_t *tn = label(page, &font_m14, DIM, L("nieuw"));
  lv_obj_align_to(tn, meter, LV_ALIGN_OUT_TOP_MID, 0, small ? 0 : -2);
  lv_obj_t *tv = label(page, &font_m14, DIM, L("vol"));
  lv_obj_align_to(tv, meter, LV_ALIGN_OUT_BOTTOM_MID, 0, small ? 0 : 2);

  // Uitleg onder de klok
  int sn = springNeapToday(now);
  double toSpring, toNeap;
  if (tideKnown(now)) {
    // De eerstvolgende dag na vandaag met het grootste of kleinste getijverschil bij dit meetpunt
    const int today = tide->dayOf(now);
    const int s = tide->next(getij::SPRING, today + 1), n = tide->next(getij::NEAP, today + 1);
    toSpring = s < 0 ? 99 : s - today;
    toNeap = n < 0 ? 99 : n - today;
  } else {
    // Zonder getij: tot het begin van de volgende periode (een dag na de maanfase)
    const double lag = perDay / 360;
    toSpring = fmin(daysUntil(phase, lag), daysUntil(phase, 0.5 + lag));
    toNeap = fmin(daysUntil(phase, 0.25 + lag), daysUntil(phase, 0.75 + lag));
  }
  lv_obj_t *st = label(page, &font_sb16, sn > 0 ? MEAS : sn < 0 ? LEG : TEXT,
                       sn > 0 ? L("Springtij") : sn < 0 ? L("Doodtij") : (toSpring < toNeap ? L("Naar springtij") : L("Naar doodtij")));
  lv_obj_t *sd = label(page, &font_m14, DIM);
  int days = (int)lround(sn > 0 ? toNeap : sn < 0 ? toSpring : fmin(toSpring, toNeap));
  const char *what = sn > 0 ? L("doodtij") : sn < 0 ? L("springtij") : (toSpring < toNeap ? L("springtij") : L("doodtij"));
  if (days <= 1) lv_label_set_text_fmt(sd, L("%s over 1 dag"), what);
  else if (days < 99) lv_label_set_text_fmt(sd, L("%s over %d dagen"), what, days);
  lv_obj_set_pos(st, 0, 0);
  lv_obj_update_layout(st);
  lv_obj_update_layout(sd);
  lv_obj_set_pos(st, K.stateX - lv_obj_get_width(st) / 2, K.stateY);
  lv_obj_set_pos(sd, K.stateX - lv_obj_get_width(sd) / 2, K.daysY);

  lv_obj_t *hint = label(page, &font_m14, DIM, L("springtij"));
  lv_obj_t *hint2 = label(page, &font_m14, DIM, L("doodtij"));
  lv_obj_t *dot1 = box(page), *dot2 = box(page);
  lv_obj_t *dots[2] = {dot1, dot2};
  for (lv_obj_t *d : dots) {
    lv_obj_set_size(d, 14, 4);
    lv_obj_set_style_bg_opa(d, LV_OPA_COVER, 0);
  }
  lv_obj_set_style_bg_color(dot1, c(MEAS), 0);
  lv_obj_set_style_bg_color(dot2, c(ASTRO), 0);
  lv_obj_set_pos(dot1, K.dot1X, K.dot1Y);
  lv_obj_set_pos(hint, K.dot1X + 20, K.dot1Y - 8);
  // Naast elkaar (rond en breed): opschuiven als de tekst langer is, zoals in het Engels
  lv_obj_update_layout(hint);
  const int dot2X = K.dot2Y == K.dot1Y ? LV_MAX(K.dot2X, lv_obj_get_x2(hint) + 14) : K.dot2X;
  lv_obj_set_pos(dot2, dot2X, K.dot2Y);
  lv_obj_set_pos(hint2, dot2X + 20, K.dot2Y - 8);

  // Kruisje om terug te gaan (tik ergens werkt ook): rond scherm bovenaan in het midden,
  // want de hoeken vallen weg; brede en kleine schermen rechtsboven.
  placeClose(moonScreen);
}

// ---- Instellingen ---------------------------------------------------------------------------
void renderSettings() {
  lv_label_set_text_fmt(valBack, L("%d u"), hoursBack);
  lv_label_set_text_fmt(valAhead, L("%d u"), hoursAhead);
  int vals[2] = {hoursBack, hoursAhead};
  for (int i = 0; i < 2; ++i) {
    if (vals[i] <= 1) lv_obj_add_state(btnMinus[i], LV_STATE_DISABLED);
    else lv_obj_clear_state(btnMinus[i], LV_STATE_DISABLED);
    if (vals[i] >= WINDOW_MAX) lv_obj_add_state(btnPlus[i], LV_STATE_DISABLED);
    else lv_obj_clear_state(btnPlus[i], LV_STATE_DISABLED);
  }
}

void applyWindow(int back, int ahead) {
  hoursBack = back < 1 ? 1 : back > WINDOW_MAX ? WINDOW_MAX : back;
  hoursAhead = ahead < 1 ? 1 : ahead > WINDOW_MAX ? WINDOW_MAX : ahead;
  viewCustom = false;
  cursorSet = false;
  renderSettings();
  renderChart();
  renderValue();
}

void toast(const char *text) {
  strlcpy(toastText, text, sizeof(toastText));
  toastUntil = lv_tick_get() + 2500;
  renderStat();
}

// ---- Bediening van de grafiek ------------------------------------------------------------
// Toestand van een aanraking (zie touch()): slepen of knijpen in de grafiek, of vegen
// over naam en getal. `moved` laat LVGL-tikken die bij zo'n beweging horen negeren.
enum class Gesture { None, Chart, Pinch, PinchDone, Swipe };
struct {
  bool down = false;
  bool moved = false;
  Gesture kind = Gesture::None;
  int16_t x0 = 0, y0 = 0, lastX = 0, lastY = 0;
  double start = 0, span = 0;  // venster bij het begin
  double dist0 = 0, focusT = 0, focusFrac = 0;
} g;
lv_timer_t *tapTimer = nullptr;

void backToNow() {
  viewCustom = false;
  cursorSet = false;
  renderChart();
  renderValue();
}

void onNowButton(lv_event_t *) { backToNow(); }

// Cursorlijn naar een plek in de grafiek.
void setCursorAt(int x) {
  double f = (double)(x - CH_L) / CH_W;
  f = f < 0 ? 0 : f > 1 ? 1 : f;
  cursorT = viewStart + f * viewSpan;
  cursorSet = true;
  renderChart();
  renderValue();
}

void onSingleTap(lv_timer_t *) {
  tapTimer = nullptr;
  setCursorAt(g.x0);
}

// Een tik zet de cursorlijn op die plek (zonder slepen); een tweede tik binnen 300 ms
// (dubbeltik) gaat terug naar nu.
void onShortClick(lv_event_t *) {
  if (g.moved) return;
  if (tapTimer) {
    lv_timer_del(tapTimer);
    tapTimer = nullptr;
    backToNow();
    return;
  }
  tapTimer = lv_timer_create(onSingleTap, 300, nullptr);
  lv_timer_set_repeat_count(tapTimer, 1);
}

void onChartLongPress(lv_event_t *e);

void onOpenSettings(lv_event_t *);
void onChartLongPress(lv_event_t *e) {
  if (!g.moved) onOpenSettings(e);
}

void onOpenSettings(lv_event_t *) {
  if (tapTimer) {
    lv_timer_del(tapTimer);
    tapTimer = nullptr;
  }
  renderSettings();
  lv_obj_scroll_to_y(settings, 0, LV_ANIM_OFF);
  lv_obj_clear_flag(settings, LV_OBJ_FLAG_HIDDEN);
}

void closePicker();

void onDone(lv_event_t *) {
  closePicker();
  lv_obj_add_flag(settings, LV_OBJ_FLAG_HIDDEN);
  if (cb.windowChanged) cb.windowChanged(hoursBack, hoursAhead);
  if (cb.brightnessChanged) cb.brightnessChanged(brightness);
}

void onStep(lv_event_t *e) {
  intptr_t code = (intptr_t)lv_event_get_user_data(e);  // 0/1 = terug -/+, 2/3 = vooruit -/+
  int d = (code % 2) ? 1 : -1;
  if (code < 2) applyWindow(hoursBack + d, hoursAhead);
  else applyWindow(hoursBack, hoursAhead + d);
}

// Alarm: Uit, RWS (grenzen van Rijkswaterstaat) of Eigen (niveau met - en +).
constexpr int CUSTOM_MIN = -500, CUSTOM_MAX = 6000;

void renderWarnSetting() {
  int sel = warnMode == 0 ? 0 : warnMode == WARN_RWS ? 1 : 2;
  for (int i = 0; i < 3; ++i) {
    styleChoice(warnSeg[i], i == sel);
  }
  char v[16];
  fmtSigned(v, sizeof(v), display(isCustom(warnMode) ? warnMode : customLevel));
  lv_label_set_text(valWarn, v);
  bool custom = isCustom(warnMode);
  lv_obj_set_style_opa(warnRow, custom ? LV_OPA_COVER : LV_OPA_40, 0);
  for (int i = 0; i < 2; ++i) {
    bool end = i == 0 ? customLevel <= CUSTOM_MIN : customLevel >= CUSTOM_MAX;
    if (!custom || end) lv_obj_add_state(btnWarn[i], LV_STATE_DISABLED);
    else lv_obj_clear_state(btnWarn[i], LV_STATE_DISABLED);
  }
  bool hasRws = rwsLow != NO_LEVEL;
  for (int k = 0; k < 4; ++k) hasRws |= rwsLevels[k] != NO_LEVEL;
  if (isCustom(warnMode)) lv_label_set_text_fmt(lblWarnSub, L("eigen grens in %s, lijn in de grafiek"), unitShown());
  else lv_label_set_text(lblWarnSub, warnMode != WARN_RWS ? L("geen waarschuwing")
                                     : hasRws ? L("grenzen van Rijkswaterstaat voor dit meetpunt (boven en onder)")
                                              : L("dit meetpunt heeft geen grenzen van Rijkswaterstaat"));
}

void refreshWarning();

void setWarnModeUi(int mode) {
  warnMode = mode;
  if (isCustom(mode)) customLevel = mode;
  renderWarnSetting();
  refreshWarning();
  if (cb.warnLevelChanged) cb.warnLevelChanged(warnMode);
}

void onWarnSeg(lv_event_t *e) {
  intptr_t i = (intptr_t)lv_event_get_user_data(e);
  if (i == 2 && !isCustom(warnMode) && customLevel == 200 && shown.valid && shown.lastMeasurement != NO_VALUE) {
    // Eerste keer eigen niveau: iets boven de huidige stand
    customLevel = (int)floor(shown.lastMeasurement / 10.0) * 10 + 50;
  }
  setWarnModeUi(i == 0 ? 0 : i == 1 ? -1 : customLevel == 0 ? 10 : customLevel);
}

void onWarnStep(lv_event_t *e) {
  if (!isCustom(warnMode)) return;
  bool up = (intptr_t)lv_event_get_user_data(e);
  int lvl = warnMode + (up ? 10 : -10);
  if (lvl == 0) lvl = up ? 10 : -10;  // 0 betekent "uit"
  if (lvl < CUSTOM_MIN) lvl = CUSTOM_MIN;
  if (lvl > CUSTOM_MAX) lvl = CUSTOM_MAX;
  setWarnModeUi(lvl);
}

void onAllToggle(lv_event_t *e) {
  allStations = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
  if (cb.allStationsChanged) cb.allStationsChanged(allStations);
}

void renderNightSetting() {
  for (int i = 0; i < 3; ++i) {
    styleChoice(nightSeg[i], i == nightMode);
  }
  char buf[96];
  if (nightMode == NIGHT_ON) strlcpy(buf, L("altijd rood en gedimd"), sizeof(buf));
  else if (nightMode == NIGHT_AUTO && nightInfo[0]) snprintf(buf, sizeof(buf), L("%s (zon onder/op)"), nightInfo);
  else if (nightMode == NIGHT_AUTO) strlcpy(buf, L("van zonsondergang tot zonsopgang"), sizeof(buf));
  else strlcpy(buf, L("gewone kleuren"), sizeof(buf));
  lv_label_set_text(lblNightSub, buf);
}

void onNightSeg(lv_event_t *e) {
  nightMode = (int)(intptr_t)lv_event_get_user_data(e);
  renderNightSetting();
  if (cb.nightModeChanged) cb.nightModeChanged(nightMode);
}

void onBrightness(lv_event_t *e) {
  brightness = lv_slider_get_value(lv_event_get_target(e));
  if (cb.brightnessChanged) cb.brightnessChanged(brightness);
}

void renderPill() {
  lv_label_set_text(pillTitle, stationFixed ? L("Meetpunt: vast") : L("Meetpunt: automatisch"));
  char km[16];
  fmtKm(stationKm, km, sizeof(km));
  if (stationKm > 0)
    lv_label_set_text_fmt(pillSub, "%s km %s %s", km, DOT, stationNameBuf);
  else
    lv_label_set_text(pillSub, stationNameBuf);
}

// ---- Naam van het meetpunt ------------------------------------------------------------------
int stationW = 290;  // breedte van het naamvak
// Rusttoestand: zo breed als het vak, gecentreerd op het ronde scherm, te lange
// namen afgekapt met "...".
void stationLabelRest() {
  lv_anim_del(lblStation, nullptr);
  lv_label_set_long_mode(lblStation, LV_LABEL_LONG_DOT);
  lv_obj_set_width(lblStation, stationW);
  lv_obj_set_style_text_align(lblStation, wide ? LV_TEXT_ALIGN_LEFT : LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_pos(lblStation, 0, 0);
}

void stationScrollX(void *o, int32_t x) { lv_obj_set_x((lv_obj_t *)o, x); }
void stationScrollDone(lv_anim_t *) { stationLabelRest(); }

// Een keer naar links schuiven tot het eind van de naam, even wachten en terug.
void onStationTap(lv_event_t *) {
  if (g.moved) return;  // was een veeg naar een ander meetpunt
  if (lv_anim_get(lblStation, stationScrollX)) return;  // schuift al
  lv_label_set_long_mode(lblStation, LV_LABEL_LONG_CLIP);  // zet de "..." terug naar de tekst
  lv_point_t sz;
  lv_txt_get_size(&sz, lv_label_get_text(lblStation), fStation, 0, 0, LV_COORD_MAX, LV_TEXT_FLAG_NONE);
  int over = sz.x - stationW;
  if (over <= 0) {  // past al
    stationLabelRest();
    return;
  }
  lv_obj_set_width(lblStation, sz.x);
  lv_obj_set_style_text_align(lblStation, LV_TEXT_ALIGN_LEFT, 0);
  lv_anim_t a;
  lv_anim_init(&a);
  lv_anim_set_var(&a, lblStation);
  lv_anim_set_exec_cb(&a, stationScrollX);
  lv_anim_set_values(&a, 0, -over);
  lv_anim_set_time(&a, 400 + over * 1000 / 60);  // ongeveer 60 pixels per seconde
  lv_anim_set_delay(&a, 300);
  lv_anim_set_playback_delay(&a, 1500);
  lv_anim_set_playback_time(&a, 400);
  lv_anim_set_path_cb(&a, lv_anim_path_ease_in_out);
  lv_anim_set_ready_cb(&a, stationScrollDone);
  lv_anim_start(&a);
}

// ---- Meetpunt kiezen -------------------------------------------------------------------------
void closePicker() {
  if (picker) lv_obj_del(picker);  // lijst alleen in het geheugen zolang hij open is
  picker = nullptr;
  pickerList = nullptr;
  pickerSort[0] = pickerSort[1] = nullptr;
}

void onPickerBack(lv_event_t *) { closePicker(); }

constexpr int PICKER_PAGE = 40;  // rijen per pagina: honderden rijen passen niet in het interne geheugen
uint16_t pickerOrder[AANTAL_STATIONS];
float pickerDist[AANTAL_STATIONS];
int pickerCount = 0;         // meetpunten in de lijst (na het filter)
int pickerPage = 0;          // getoonde pagina
int pickerPinned = -1;       // gekozen meetpunt bovenaan als het niet op de eerste pagina staat
bool pickerByName = false;   // sorteren op naam in plaats van afstand
int pickerRowW() { return wide ? 540 : small ? 296 : 330; }
constexpr intptr_t PICK_AUTO = -1, PICK_MORE = -2, PICK_PREV = -3;

void fillPickerPage(void *);

void onPickStation(lv_event_t *e) {
  intptr_t idx = (intptr_t)lv_event_get_user_data(e);
  if (idx == PICK_MORE || idx == PICK_PREV) {  // andere pagina; na dit event opnieuw opbouwen
    pickerPage += idx == PICK_MORE ? 1 : -1;
    lv_async_call(fillPickerPage, nullptr);
    return;
  }
  const char *code = idx == PICK_AUTO ? "" : STATIONS[idx].code;
  closePicker();
  if (strcmp(code, selectedCode) == 0) return;
  strlcpy(selectedCode, code, sizeof(selectedCode));
  if (cb.stationChanged) cb.stationChanged(code);
}

lv_obj_t *pickerRow(lv_obj_t *list, const char *name, const char *right, bool selected, intptr_t idx,
                    bool onlyMeasurement = false) {
  lv_obj_t *row = lv_btn_create(list);
  styleRoundButton(row, pickerRowW(), LV_SIZE_CONTENT, selected ? DONE : BTN);
  lv_obj_set_style_min_height(row, small ? 40 : 46, 0);
  lv_obj_set_style_pad_ver(row, small ? 5 : 7, 0);
  lv_obj_set_style_radius(row, small ? 20 : 23, 0);
  lv_obj_add_event_cb(row, onPickStation, LV_EVENT_CLICKED, (void *)idx);
  lv_obj_t *n = label(row, fLegend, TEXT);
  lv_label_set_long_mode(n, LV_LABEL_LONG_WRAP);  // lange namen op twee regels
  lv_obj_set_width(n, pickerRowW() - 110);
  if (onlyMeasurement) {
    lv_label_set_recolor(n, true);
    lv_label_set_text_fmt(n, "%s\n#%06X %s#", name, (unsigned)(selected ? TEXT : DIM), L("alleen meting"));
  } else {
    lv_label_set_text(n, name);
  }
  lv_obj_align(n, LV_ALIGN_LEFT_MID, small ? 4 : 8, 0);
  lv_obj_t *r = label(row, fSmall, selected ? TEXT : DIM, right);
  lv_obj_align(r, LV_ALIGN_RIGHT_MID, -8, 0);
  return row;
}

lv_obj_t *pageButton(const char *text, intptr_t idx) {
  lv_obj_t *b = lv_btn_create(pickerList);
  styleRoundButton(b, pickerRowW(), small ? 40 : 46, BG);
  lv_obj_set_style_radius(b, small ? 20 : 23, 0);
  lv_obj_add_event_cb(b, onPickStation, LV_EVENT_CLICKED, (void *)idx);
  lv_obj_center(label(b, fLegend, MEAS, text));
  return b;
}

// Lijst opbouwen voor pickerPage: Automatisch, het vastgezette meetpunt, "Vorige",
// hooguit PICKER_PAGE meetpunten en "Meer".
void fillPickerPage(void *) {
  if (!pickerList) return;
  lv_obj_clean(pickerList);
  lv_obj_t *selRow = pickerRow(pickerList, L("Automatisch"), L("dichtstbij"), selectedCode[0] == 0, PICK_AUTO);
  char right[24], km[16];
  if (pickerPinned >= 0) {
    fmtKm(pickerDist[pickerPinned], km, sizeof(km));
    snprintf(right, sizeof(right), "%s km", km);
    selRow = pickerRow(pickerList, STATIONS[pickerPinned].naam, right, true, pickerPinned,
                       !STATIONS[pickerPinned].full());
  }
  lv_obj_t *first = nullptr;
  if (pickerPage > 0) first = pageButton(L("Vorige meetpunten"), PICK_PREV);
  int from = pickerPage * PICKER_PAGE, to = from + PICKER_PAGE;
  if (to > pickerCount) to = pickerCount;
  for (int k = from; k < to; ++k) {
    int i = pickerOrder[k];
    if (i == pickerPinned) continue;  // staat al bovenaan
    fmtKm(pickerDist[i], km, sizeof(km));
    snprintf(right, sizeof(right), "%s km", km);
    bool sel = strcmp(STATIONS[i].code, selectedCode) == 0;
    lv_obj_t *row = pickerRow(pickerList, STATIONS[i].naam, right, sel, i, !STATIONS[i].full());
    if (sel) selRow = row;
  }
  if (to < pickerCount) pageButton(L("Meer meetpunten"), PICK_MORE);
  lv_obj_update_layout(pickerList);
  if (pickerPage > 0) lv_obj_scroll_to_view(first, LV_ANIM_OFF);
  else if (pickerByName && selectedCode[0] == 0) lv_obj_scroll_to_y(pickerList, 0, LV_ANIM_OFF);
  else lv_obj_scroll_to_view(selRow, LV_ANIM_OFF);
  for (int i = 0; i < 2; ++i)
    if (pickerSort[i]) styleChoice(pickerSort[i], pickerByName == (i == 1));
}

// "'s-Gravenhage" sorteert onder de G.
const char *sortName(const char *n) { return strncmp(n, "'s-", 3) == 0 ? n + 3 : n; }

bool pickerBefore(int a, int b) {
  if (pickerByName) return strcasecmp(sortName(STATIONS[a].naam), sortName(STATIONS[b].naam)) < 0;
  return pickerDist[a] < pickerDist[b];
}

// Lijst sorteren en filteren en de eerste pagina tonen. Zonder "Alle meetpunten"
// alleen meetpunten met verwachting of getij (het gekozen meetpunt altijd).
void sortStations() {
  pickerCount = 0;
  for (int i = 0; i < AANTAL_STATIONS; ++i) {
    pickerDist[i] = (float)distanceKm(homeLat, homeLon, STATIONS[i]);
    if (allStations || STATIONS[i].full() || strcmp(STATIONS[i].code, selectedCode) == 0)
      pickerOrder[pickerCount++] = i;
  }
  for (int i = 1; i < pickerCount; ++i)  // invoegsorteren: een paar honderd punten
    for (int j = i; j > 0 && pickerBefore(pickerOrder[j], pickerOrder[j - 1]); --j) {
      uint16_t t = pickerOrder[j];
      pickerOrder[j] = pickerOrder[j - 1];
      pickerOrder[j - 1] = t;
    }
}

void fillPicker() {
  sortStations();
  // Staat het gekozen meetpunt niet op de eerste pagina, dan komt het bovenaan.
  pickerPinned = -1;
  for (int k = PICKER_PAGE; k < pickerCount; ++k)
    if (strcmp(STATIONS[pickerOrder[k]].code, selectedCode) == 0) pickerPinned = pickerOrder[k];
  pickerPage = 0;
  fillPickerPage(nullptr);
}

// De sorteerknoppen zitten niet in de lijst, dus direct opnieuw opbouwen kan.
void onPickerSort(lv_event_t *e) {
  pickerByName = lv_event_get_user_data(e) != nullptr;
  fillPicker();
}

// Veeg over naam of getal: het volgende (dir = +1, verder weg) of vorige meetpunt
// in de lijst op afstand. Het gekozen meetpunt staat daarna vast.
void stationStep(int dir) {
  if (!pickerEnabled || !currentCode[0]) return;
  bool byName = pickerByName;
  pickerByName = false;
  sortStations();
  pickerByName = byName;
  int at = -1;
  for (int k = 0; k < pickerCount; ++k)
    if (strcmp(STATIONS[pickerOrder[k]].code, currentCode) == 0) at = k;
  int to = at < 0 ? 0 : at + dir;
  if (to < 0 || to >= pickerCount) {
    toast(dir > 0 ? L("Geen verder meetpunt") : L("Dit is het dichtstbijzijnde meetpunt"));
    return;
  }
  const char *code = STATIONS[pickerOrder[to]].code;
  strlcpy(selectedCode, code, sizeof(selectedCode));
  strlcpy(currentCode, code, sizeof(currentCode));
  if (cb.stationChanged) cb.stationChanged(code);
}

void onOpenPlace(lv_event_t *) { openPlaceSetup(); }

void onOpenPicker(lv_event_t *) {
  if (!pickerEnabled || picker) return;
  picker = lv_obj_create(lv_obj_get_parent(settings));
  lv_obj_remove_style_all(picker);
  lv_obj_set_size(picker, SCR_W, SCR_H);
  lv_obj_set_style_bg_color(picker, c(BG), 0);
  lv_obj_set_style_bg_opa(picker, LV_OPA_COVER, 0);
  lv_obj_clear_flag(picker, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_add_flag(picker, LV_OBJ_FLAG_CLICKABLE);  // tikken gaan niet door naar de instellingen
  // Klein scherm: geen plek voor een titel naast de knoppen
  if (!small) lv_obj_align(label(picker, &font_b22, TEXT, L("Meetpunt")), LV_ALIGN_TOP_MID, 0, wide ? 16 : 40);

  // Bovenaan: de plaats waarvandaan de afstanden gelden, en sorteren op afstand of op naam
  const int rowW = pickerRowW(), x0 = (SCR_W - rowW) / 2, yCtl = wide ? 56 : small ? 6 : 76;
  const int wNear = wide ? 120 : small ? 78 : 88, wName = wide ? 70 : 50, gap = 6;
  const int wPlace = rowW - wNear - wName - 2 * gap - (small ? 32 : 0);  // klein: rechts staat het kruisje
  lv_obj_t *from = lv_btn_create(picker);
  styleRoundButton(from, wPlace, 38, BTN);
  lv_obj_set_style_pad_all(from, 0, 0);
  lv_obj_set_pos(from, x0, yCtl);
  lv_obj_t *fromLbl = label(from, fLegend, MEAS);
  lv_label_set_text_fmt(fromLbl, small ? "%s" : L("Bij %s"), placeName()[0] ? placeName() : L("plaats"));
  lv_label_set_long_mode(fromLbl, LV_LABEL_LONG_DOT);
  lv_obj_set_size(fromLbl, wPlace - 20, lv_font_get_line_height(fLegend));
  lv_obj_set_style_text_align(fromLbl, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_center(fromLbl);
  lv_obj_add_event_cb(from, onOpenPlace, LV_EVENT_CLICKED, nullptr);
  for (int i = 0; i < 2; ++i) {
    lv_obj_t *b = pickerSort[i] = lv_btn_create(picker);
    styleRoundButton(b, i ? wName : wNear, 38, BTN);
    lv_obj_set_style_pad_all(b, 0, 0);
    lv_obj_set_pos(b, x0 + wPlace + gap + (i ? wNear + gap : 0), yCtl);
    lv_obj_center(label(b, fLegend, TEXT, i ? "A-Z" : L("Dichtbij")));
    lv_obj_add_event_cb(b, onPickerSort, LV_EVENT_CLICKED, (void *)(intptr_t)i);
  }

  lv_obj_t *list = box(picker);
  const int yList = yCtl + (small ? 44 : 48), yBack = wide ? SCR_H - 8 : small ? SCR_H - 4 : 420;  // onderkant van de lijst
  lv_obj_set_size(list, rowW + 16, yBack - 10 - yList);
  lv_obj_set_pos(list, x0 - 8, yList);
  lv_obj_set_flex_flow(list, LV_FLEX_FLOW_COLUMN);
  lv_obj_set_flex_align(list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_set_style_pad_row(list, 6, 0);
  lv_obj_add_flag(list, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_set_scroll_dir(list, LV_DIR_VER);
  lv_obj_set_scrollbar_mode(list, LV_SCROLLBAR_MODE_OFF);
  pickerList = list;
  fillPicker();

  placeClose(picker, onPickerBack);
}

// Rij met naam, −, waarde en + (uren terug/vooruit, waarschuwing)
lv_obj_t *stepRow(lv_obj_t *parent, int col, int y, const char *name, lv_obj_t **btnMin, lv_obj_t **btnMax,
                  lv_event_cb_t cbFn, intptr_t minusData, intptr_t plusData) {
  // Klein scherm: smallere rij en kleinere knoppen; y is dan de echte positie.
  const int bs = small ? 42 : 52;
  lv_obj_t *row = box(parent);
  place(row, col, 70, y);
  lv_obj_set_size(row, small ? 296 : 340, bs);
  lv_obj_set_flex_flow(row, LV_FLEX_FLOW_ROW);
  lv_obj_set_flex_align(row, LV_FLEX_ALIGN_SPACE_BETWEEN, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_t *k = label(row, fUnit, STN, name);
  lv_obj_set_width(k, small ? 96 : 104);
  *btnMin = lv_btn_create(row);
  styleRoundButton(*btnMin, bs, bs, BTN);
  lv_obj_center(label(*btnMin, &font_b24, TEXT, MINUS));
  lv_obj_add_event_cb(*btnMin, cbFn, LV_EVENT_CLICKED, (void *)minusData);
  lv_obj_t *v = label(row, small ? &font_b22 : &font_b24, TEXT);
  lv_obj_set_width(v, small ? 76 : 80);
  lv_obj_set_style_text_align(v, LV_TEXT_ALIGN_CENTER, 0);
  *btnMax = lv_btn_create(row);
  styleRoundButton(*btnMax, bs, bs, BTN);
  lv_obj_center(label(*btnMax, &font_b24, TEXT, "+"));
  lv_obj_add_event_cb(*btnMax, cbFn, LV_EVENT_CLICKED, (void *)plusData);
  return v;
}

// ---- Uitleg ---------------------------------------------------------------------------
void onCloseInfo(lv_event_t *) {
  if (infoScreen) lv_obj_del(infoScreen);
  infoScreen = nullptr;
}

// Kop en tekst op het uitlegscherm; geeft de y onder de tekst.
int infoBlock(lv_obj_t *page, int y, int x, int w, const char *title, const char *text) {
  lv_obj_t *t = label(page, wide ? fUnit : &font_sb16, TEXT, title);
  lv_obj_set_pos(t, x, y);
  lv_obj_t *b = label(page, wide ? fLegend : fSmall, LEG, text);
  lv_label_set_recolor(b, true);
  lv_label_set_long_mode(b, LV_LABEL_LONG_WRAP);
  lv_obj_set_width(b, w);
  lv_obj_set_pos(b, x, y + (wide ? 30 : 24));
  lv_obj_update_layout(b);
  return y + (wide ? 30 : 24) + lv_obj_get_height(b) + (wide ? 18 : 14);
}

void onOpenInfo(lv_event_t *) {
  if (infoScreen) return;
  infoScreen = scrollPage();
  // Rond scherm: smallere kolom, zodat de randen niet wegvallen
  int x = small ? 12 : wide ? 40 : 70, w = small ? SCR_W - 24 : wide ? SCR_W - 80 : 340;
  int y = small ? 10 : wide ? 24 : 60;
  lv_obj_t *title = label(infoScreen, small ? &font_sb18 : &font_b22, TEXT, L("Uitleg"));
  lv_obj_align(title, LV_ALIGN_TOP_MID, 0, y);
  y += small ? 34 : 46;
  const auto block = [&](const char *title, const char *text) { y = infoBlock(infoScreen, y, x, w, title, text); };
  block(L("Lijnen"),
        L("#38BDF8 Blauw# is de gemeten waterstand, #FF7A59 oranje# de verwachting van "
          "Rijkswaterstaat (met wind en rivierwater) en #8A9AA8 grijs gestreept# het astronomisch "
          "getij: alleen zon en maan. Opzet is gemeten min astronomisch: zoveel hoger of lager "
          "staat het water door wind en afvoer."));
  block(L("Bediening"),
        L("Tik op de grafiek of schuif er met een vinger over: de lijn gaat naar dat moment en het grote getal "
          "loopt mee. Twee vingers: knijpen om te zoomen, samen opzij om te schuiven. Dubbeltik of "
          "Nu brengt je terug. Veeg over de naam of het getal voor het volgende meetpunt. Tik op de "
          "maan voor zon, maan en schemering, en op de regel met wind "
          "of temperatuur voor details."));
  block(L("Hoog- en laagwater"),
        L("HW en LW zijn het volgende hoog- en laagwater, met de dag erbij als het niet vandaag is. "
          "Staan de letters in #FF7A59 oranje#, dan komen ze uit de verwachting. In #8A9AA8 grijs# is er geen "
          "verwachting en is het alleen het astronomisch getij."));
  block(L("Getijkalender"),
        small ? L("Tik op HW en LW voor het getij van de komende weken, per dag met het getijverschil. Springtij is de "
                  "dag met het grootste verschil na nieuwe of volle maan, doodtij die met het kleinste na een kwartier. "
                  "Het is het astronomisch getij: wind en afvoer tellen niet mee.")
              : L("Tik op het kalendertje voor het getij van de komende weken, per dag met het getijverschil. Springtij is de "
                  "dag met het grootste verschil na nieuwe of volle maan, doodtij die met het kleinste na een kwartier. "
                  "Het is het astronomisch getij: wind en afvoer tellen niet mee."));
  block(L("Instellingen"),
        L("Tik op het tandwiel, of druk lang op de grafiek. Daar kies je het meetpunt, de uren terug en "
          "vooruit, de helderheid, de nachtmodus en het alarm. Verhuisd? Tik op Meetpunt en dan linksboven "
          "op je plaats. Daar hoort weer het dichtstbijzijnde meetpunt bij. Nieuwe router? Kies Wifi. Bij "
          "Weergave staan wind, temperatuur, afvoer, ALAT en de taal."));
  block(L("Agger"),
        L("Een dubbel laagwater, zoals bij Hoek van Holland: het water zakt, stijgt een klein beetje "
          "en zakt daarna nog een keer. Het scherm toont het eerstvolgende laagwater en noemt het "
          "andere eronder."));
  block(L("Grenzen"),
        L("Kies bij Alarm RWS voor de grenzen van Rijkswaterstaat: #F6C04F geel# licht verhoogd, "
          "#FF9F43 oranje# verhoogd, #FF7A6B rood# hoogwater en extreem, #C084FC paars# verlaagd. "
          "Voorbij een grens kleurt het vlak tussen lijn en grens."));
  block(L("Hoogtes"),
        L("cm NAP: Normaal Amsterdams Peil. Op zee cm MSL: gemiddeld zeeniveau. cm ALAT: het vlak van de "
          "zeekaart (vroeger LAT). Tel de kaartdiepte erbij op en je hebt de echte waterdiepte."));
  block(L("Bronnen"),
        L("Rijkswaterstaat (open data, rijkswaterstaatdata.nl). Wind: Open-Meteo.com (CC BY 4.0). "
          "NAP en ALAT: Dienst der Hydrografie (NLLAT2018). Plaatsnamen: GeoNames (CC BY 4.0). "
          "Locatie bepalen via wifi: beaconDB. "
          "Gemaakt door Marc Elvery met Claude. Vrije software (GPL-3.0): "
          "github.com/doc-nl/waterstand. Dit scherm is niet van Rijkswaterstaat."));
  char version[48];
  snprintf(version, sizeof(version), L("Versie %s"), VERSIE);
  lv_obj_set_pos(label(infoScreen, fSmall, DIM, version), x, y);
  y += lv_font_get_line_height(fSmall) + 8;
  lv_obj_t *pad = box(infoScreen);  // ruimte onderaan, zodat de laatste tekst midden in beeld kan
  lv_obj_set_size(pad, 1, small ? 16 : wide ? 24 : 120);
  lv_obj_set_pos(pad, 0, y);
  placeClose(infoScreen, onCloseInfo);
}

// ---- Wind, water en afvoer (tik op de regel) ----------------------------------------------
// Zelfde soort scherm als de uitleg; sluiten met het kruisje.
void windBlock(char *txt, size_t len) {
  const Wind &w = shownExtra.wind;
  char now[48], hm[8];
  fmtWind(now, sizeof(now), w.now);
  size_t n = snprintf(txt, len, L("#EAF2F6 %s#, %d m/s (%d km/u)."), now, (int)lroundf(w.now.speed),
                      (int)lroundf(w.now.speed * 3.6f));
  if (w.maxGust.time && n < len) {
    fmtClock(w.maxGust.time, hm, sizeof(hm));
    n += snprintf(txt + n, len - n, L(" Zwaarste stoot de komende 12 uur: %d Bft (%d km/u) om %s."),
                  wind::beaufort(w.maxGust.gust), (int)lroundf(w.maxGust.gust * 3.6f), hm);
  }
  for (int i = 0; i < w.aheadCount && n < len; ++i) {
    fmtClock(w.ahead[i].time, hm, sizeof(hm));
    fmtWind(now, sizeof(now), w.ahead[i]);
    n += snprintf(txt + n, len - n, "\n%s  %s", hm, now);
  }
}

void onOpenExtra(lv_event_t *) {
  if (infoScreen || !shownExtra.valid) return;
  infoScreen = scrollPage();
  int x = small ? 12 : wide ? 40 : 70, w = small ? SCR_W - 24 : wide ? SCR_W - 80 : 340;
  int y = small ? 10 : wide ? 24 : 60;
  lv_obj_align(label(infoScreen, small ? &font_sb18 : &font_b22, TEXT, L("Wind en water")), LV_ALIGN_TOP_MID, 0, y);
  y += small ? 34 : 46;

  char txt[320], v[24], t[8], km[16];
  if (extraParts & EXTRA_WIND) {
    if (shownExtra.wind.valid) windBlock(txt, sizeof(txt));
    else strlcpy(txt, L("Nu niet beschikbaar."), sizeof(txt));
    y = infoBlock(infoScreen, y, x, w, L("Wind bij het meetpunt"), txt);
  }

  if (extraParts & EXTRA_TEMP) {
    if (shownExtra.hasTemp) {
      fmtTemp(v, sizeof(v), shownExtra.temp);
      fmtClock(shownExtra.tempTime, t, sizeof(t));
      fmtKm(shownExtra.tempKm, km, sizeof(km));
      if (shownExtra.tempKm < 1)
        snprintf(txt, sizeof(txt), L("#EAF2F6 %s °C#, gemeten om %s bij %s."), v, t,
                 shownExtra.tempName ? shownExtra.tempName : L("dit meetpunt"));
      else
        snprintf(txt, sizeof(txt), L("#EAF2F6 %s °C#, gemeten om %s bij %s, %s km van dit meetpunt."), v, t,
                 shownExtra.tempName ? shownExtra.tempName : "?", km);
    } else {
      strlcpy(txt, L("Geen meetpunt met watertemperatuur binnen 40 km."), sizeof(txt));
    }
    y = infoBlock(infoScreen, y, x, w, L("Watertemperatuur"), txt);
  }

  static const char *const TITLES[RIVERS] = {"Afvoer Rijn bij Lobith", "Afvoer Maas bij Megen"};
  for (int r = 0; r < RIVERS && (extraParts & EXTRA_FLOW); ++r) {
    if (!shownExtra.hasFlow[r]) {
      strlcpy(txt, L("Nu niet beschikbaar."), sizeof(txt));
    } else {
      char q[16], q24[16];
      fmtThousands(q, sizeof(q), shownExtra.flow[r]);
      if (shownExtra.flow24[r] >= 0) {
        fmtThousands(q24, sizeof(q24), shownExtra.flow24[r]);
        snprintf(txt, sizeof(txt), L("#EAF2F6 %s m³/s# gemeten, over 24 uur %s m³/s verwacht."), q, q24);
      } else {
        snprintf(txt, sizeof(txt), L("#EAF2F6 %s m³/s# gemeten."), q);
      }
    }
    y = infoBlock(infoScreen, y, x, w, L(TITLES[r]), txt);
  }
  if (extraParts & EXTRA_FLOW)
    y = infoBlock(infoScreen, y, x, w, L("Wat is afvoer?"),
                  L("Hoeveel rivierwater er per seconde langskomt. Bij Lobith komt de Rijn Nederland binnen, bij "
                    "Megen is de Maas al door Limburg en Brabant. Een hoge afvoer geeft hogere waterstanden langs "
                    "de rivieren, tot in de Biesbosch en rond Dordrecht, vooral samen met hoog tij. Gemiddeld voert "
                    "de Rijn zo'n 2.200 m³/s af en de Maas zo'n 250 m³/s."));
  y = infoBlock(infoScreen, y, x, w, L("Bronnen"),
                L("Water: Rijkswaterstaat (open data). Wind: Open-Meteo.com (CC BY 4.0), uit een weermodel. "
                  "Elke 15 minuten opgehaald."));
  lv_obj_t *pad = box(infoScreen);  // ruimte onderaan, zodat de laatste tekst midden in beeld kan
  lv_obj_set_size(pad, 1, small ? 16 : wide ? 24 : 120);
  lv_obj_set_pos(pad, 0, y);
  placeClose(infoScreen, onCloseInfo);
}

void onOpenWifi(lv_event_t *) { openWifiSetup(); }

void onOpenCalendar(lv_event_t *) {
  if (g.moved || !tide->valid || !tide->count) return;
  openCalendar(stationNameBuf, *tide);
}

// ---- Weergave: wind, temperatuur, afvoer, ALAT en taal ---------------------------------------
// ALAT aan of uit, of een ander meetpunt: alle hoogtes opnieuw.
void applyAlat() {
  if (lblUnit) lv_label_set_text(lblUnit, unitShown());
  rangeHold = false;
  renderWarnSetting();
  renderValue();
  renderChart();
  renderTides();
  renderStat();
}

constexpr intptr_t SW_ALAT = 0;  // de andere schakelaars hebben hun ExtraParts-bit

void onDisplaySwitch(lv_event_t *e) {
  const bool on = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
  const intptr_t part = (intptr_t)lv_event_get_user_data(e);
  if (part == SW_ALAT) {
    alatOn = on;
    applyAlat();
    if (cb.alatChanged) cb.alatChanged(on);
    return;
  }
  extraParts = on ? extraParts | part : extraParts & ~part;
  renderTides();
  if (cb.extraChanged) cb.extraChanged(extraParts);
}

void onLanguage(lv_event_t *e) {
  const int language = (int)(intptr_t)lv_event_get_user_data(e);
  if (language != taal::huidig() && cb.languageChanged) cb.languageChanged(language);
}

void onOpenDisplay(lv_event_t *) {
  if (infoScreen) return;
  infoScreen = scrollPage();
  const int w = small ? SCR_W - 24 : wide ? 540 : 340, x = (SCR_W - w) / 2;
  int y = small ? 10 : wide ? 24 : 60;
  lv_obj_align(label(infoScreen, small ? &font_sb18 : &font_b22, TEXT, L("Weergave")), LV_ALIGN_TOP_MID, 0, y);
  y += small ? 34 : 46;

  char alat[96];
  const int offset = napAboveAlat(currentCode);
  if (offset) snprintf(alat, sizeof(alat), L("het vlak van de zeekaart; NAP ligt hier %d cm boven ALAT"), offset);
  else strlcpy(alat, L("het vlak van de zeekaart; niet bij dit meetpunt"), sizeof(alat));
  struct {
    const char *name, *sub;
    intptr_t part;
    bool on;
  } rows[] = {
      {L("Wind"), L("kracht, richting en stoten bij het meetpunt"), EXTRA_WIND, (extraParts & EXTRA_WIND) != 0},
      {L("Watertemperatuur"), L("van het dichtstbijzijnde meetpunt dat die meet"), EXTRA_TEMP, (extraParts & EXTRA_TEMP) != 0},
      {L("Rivierafvoer"), L("Rijn bij Lobith en Maas bij Megen"), EXTRA_FLOW, (extraParts & EXTRA_FLOW) != 0},
      {L("Hoogte t.o.v. ALAT"), alat, SW_ALAT, alatOn},
  };
  const int swW = small ? 56 : 64, swH = small ? 30 : 34;
  for (const auto &r : rows) {
    lv_obj_t *name = label(infoScreen, fUnit, TEXT, r.name);
    lv_obj_set_pos(name, x, y);
    lv_obj_t *sub = label(infoScreen, fSmall, STN, r.sub);
    lv_label_set_long_mode(sub, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(sub, w - swW - 16);
    lv_obj_set_pos(sub, x, y + lv_font_get_line_height(fUnit) + 2);
    lv_obj_t *sw = lv_switch_create(infoScreen);
    lv_obj_set_size(sw, swW, swH);
    lv_obj_set_pos(sw, x + w - swW, y + 4);
    lv_obj_set_style_bg_color(sw, c(BTN), LV_PART_MAIN);
    lv_obj_set_style_bg_color(sw, c(MEAS), (lv_style_selector_t)LV_PART_INDICATOR | LV_STATE_CHECKED);
    if (r.on) lv_obj_add_state(sw, LV_STATE_CHECKED);
    lv_obj_add_event_cb(sw, onDisplaySwitch, LV_EVENT_VALUE_CHANGED, (void *)r.part);
    lv_obj_update_layout(sub);
    y = lv_obj_get_y(sub) + lv_obj_get_height(sub) + (small ? 12 : 16);
  }

  // Taal, in de taal zelf; het scherm start daarna even opnieuw
  static const char *const LANGUAGES[2] = {"Nederlands", "English"};
  const int gap = 8, bw = (w - gap) / 2, bh = small ? 40 : 46;
  for (int i = 0; i < 2; ++i) {
    lv_obj_t *b = lv_btn_create(infoScreen);
    styleRoundButton(b, bw, bh, BTN);
    styleChoice(b, taal::huidig() == i);
    lv_obj_set_pos(b, x + i * (bw + gap), y);
    lv_obj_center(label(b, fUnit, TEXT, LANGUAGES[i]));
    lv_obj_add_event_cb(b, onLanguage, LV_EVENT_CLICKED, (void *)(intptr_t)i);
  }
  y += bh + 6;
  lv_obj_t *note = label(infoScreen, fSmall, DIM, L("Bij een andere taal start het scherm opnieuw."));
  lv_label_set_long_mode(note, LV_LABEL_LONG_WRAP);
  lv_obj_set_width(note, w);
  lv_obj_set_style_text_align(note, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_pos(note, x, y);
  lv_obj_update_layout(note);
  y += lv_obj_get_height(note);
  lv_obj_t *pad = box(infoScreen);  // ruimte onderaan, zodat de laatste regel midden in beeld kan
  lv_obj_set_size(pad, 1, small ? 16 : wide ? 24 : 120);
  lv_obj_set_pos(pad, 0, y);
  placeClose(infoScreen, onCloseInfo);
}

void buildSettings(lv_obj_t *scr, const char *stationName, bool fixedStation) {
  // Rond scherm: de instellingen schuiven verticaal. Breed scherm: twee kolommen,
  // links venster en meetpunt, rechts helderheid, nachtmodus en alarm.
  settings = lv_obj_create(scr);
  lv_obj_remove_style_all(settings);
  lv_obj_set_size(settings, SCR_W, SCR_H);
  lv_obj_set_style_bg_color(settings, c(BG), 0);
  lv_obj_set_style_bg_opa(settings, LV_OPA_COVER, 0);
  lv_obj_set_scroll_dir(settings, LV_DIR_VER);
  lv_obj_set_scrollbar_mode(settings, LV_SCROLLBAR_MODE_OFF);
  lv_obj_add_flag(settings, LV_OBJ_FLAG_HIDDEN);

  lv_obj_align(label(settings, small ? &font_sb18 : &font_b22, TEXT, L("Instellingen")), LV_ALIGN_TOP_MID, 0,
               Y(52, 20, 8));

  valBack = stepRow(settings, 0, Y(96, 76, 40), L("Terug"), &btnMinus[0], &btnPlus[0], onStep, 0, 1);
  valAhead = stepRow(settings, 0, Y(158, 142, 88), L("Vooruit"), &btnMinus[1], &btnPlus[1], onStep, 2, 3);

  // Meetpunt: tik om te kiezen (als setHome is aangeroepen)
  lv_obj_t *pill = lv_btn_create(settings);
  styleRoundButton(pill, small ? 296 : 340, Y(56, 66), BTN);
  lv_obj_set_style_radius(pill, Y(28, 33), 0);
  place(pill, 0, 70, Y(226, 212, 138));
  lv_obj_set_style_pad_all(pill, 0, 0);
  lv_obj_add_event_cb(pill, onOpenPicker, LV_EVENT_CLICKED, nullptr);
  pillTitle = label(pill, fUnit, TEXT);
  lv_obj_align(pillTitle, LV_ALIGN_TOP_MID, 0, 8);
  pillSub = label(pill, fSmall, GEAR);
  lv_label_set_long_mode(pillSub, LV_LABEL_LONG_DOT);
  lv_obj_set_size(pillSub, small ? 260 : 290, lv_font_get_line_height(fSmall));
  lv_obj_set_style_text_align(pillSub, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_align(pillSub, LV_ALIGN_TOP_MID, 0, Y(30, 36));
  strlcpy(stationNameBuf, stationName, sizeof(stationNameBuf));
  stationFixed = fixedStation;
  renderPill();

  placeMid(label(settings, small ? &font_sb15 : fLegend, STN, L("Helderheid")), 1, Y(298, 74, 196));
  slBright = lv_slider_create(settings);
  lv_obj_set_size(slBright, 260, 8);
  place(slBright, 1, 110, Y(330, 114, 222));
  lv_slider_set_range(slBright, 10, 100);
  lv_slider_set_value(slBright, brightness, LV_ANIM_OFF);
  lv_obj_set_style_bg_color(slBright, c(BTN), LV_PART_MAIN);
  lv_obj_set_style_bg_opa(slBright, LV_OPA_COVER, LV_PART_MAIN);
  lv_obj_set_style_bg_color(slBright, c(MEAS), LV_PART_INDICATOR);
  lv_obj_set_style_bg_color(slBright, c(MEAS), LV_PART_KNOB);
  lv_obj_add_event_cb(slBright, onBrightness, LV_EVENT_VALUE_CHANGED, nullptr);

  // Nachtmodus: Uit / Aan / Auto (van zonsondergang tot zonsopgang); rood en gedimd,
  // een tik geeft even de gewone kleuren
  lv_obj_t *nseg = box(settings);
  place(nseg, 1, 70, Y(346, 140, 244));
  lv_obj_set_size(nseg, small ? 296 : 340, small ? 42 : 48);
  lv_obj_set_flex_flow(nseg, LV_FLEX_FLOW_ROW);
  lv_obj_set_flex_align(nseg, LV_FLEX_ALIGN_SPACE_BETWEEN, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_t *nk = label(nseg, fUnit, STN, L("Nacht"));
  lv_obj_set_width(nk, small ? 64 : 76);
  const char *const NSEG[3] = {"Uit", "Aan", "Auto"};
  for (int i = 0; i < 3; ++i) {
    nightSeg[i] = lv_btn_create(nseg);
    styleRoundButton(nightSeg[i], small ? 72 : 84, small ? 38 : 44, BTN);
    lv_obj_set_style_bg_color(nightSeg[i], c(DONE), LV_STATE_CHECKED);
    lv_obj_set_style_radius(nightSeg[i], small ? 19 : 22, 0);
    lv_obj_center(label(nightSeg[i], fUnit, TEXT, L(NSEG[i])));
    lv_obj_add_event_cb(nightSeg[i], onNightSeg, LV_EVENT_CLICKED, (void *)(intptr_t)i);
  }
  lblNightSub = label(settings, fSmall, DIM);
  lv_label_set_long_mode(lblNightSub, LV_LABEL_LONG_WRAP);
  lv_obj_set_width(lblNightSub, small ? SCR_W - 20 : 340);
  lv_obj_set_style_text_align(lblNightSub, LV_TEXT_ALIGN_CENTER, 0);
  placeMid(lblNightSub, 1, Y(396, 192, 292));
  renderNightSetting();

  // Alle meetpunten: ook die met alleen een meting (meren, kanalen). Breed: onder het meetpunt.
  lv_obj_t *ak = label(settings, fUnit, STN, L("Alle meetpunten"));
  place(ak, wide ? 0 : 1, 92, Y(420, 300, 330));
  place(label(settings, fSmall, DIM, L("ook met alleen een meting")), wide ? 0 : 1, 92, Y(442, 332, 352));
  swAll = lv_switch_create(settings);
  lv_obj_set_size(swAll, small ? 56 : 64, small ? 30 : 34);
  if (small) lv_obj_set_pos(swAll, SCR_W - 16 - 56, 332);
  else place(swAll, wide ? 0 : 1, 324, Y(424, 302));
  lv_obj_set_style_bg_color(swAll, c(BTN), LV_PART_MAIN);
  lv_obj_set_style_bg_color(swAll, c(MEAS), (lv_style_selector_t)LV_PART_INDICATOR | LV_STATE_CHECKED);
  lv_obj_add_event_cb(swAll, onAllToggle, LV_EVENT_VALUE_CHANGED, nullptr);

  // Alarm: Uit / RWS / Eigen, met daaronder het eigen niveau (- en +)
  lv_obj_t *seg = box(settings);
  place(seg, 1, 70, Y(478, 222, 382));
  lv_obj_set_size(seg, small ? 296 : 340, small ? 42 : 48);
  lv_obj_set_flex_flow(seg, LV_FLEX_FLOW_ROW);
  lv_obj_set_flex_align(seg, LV_FLEX_ALIGN_SPACE_BETWEEN, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_t *ak2 = label(seg, fUnit, STN, L("Alarm"));
  lv_obj_set_width(ak2, small ? 64 : 76);
  const char *const SEG[3] = {"Uit", "RWS", "Eigen"};
  for (int i = 0; i < 3; ++i) {
    warnSeg[i] = lv_btn_create(seg);
    styleRoundButton(warnSeg[i], small ? 72 : 84, small ? 38 : 44, BTN);
    lv_obj_set_style_bg_color(warnSeg[i], c(DONE), LV_STATE_CHECKED);
    lv_obj_set_style_radius(warnSeg[i], small ? 19 : 22, 0);
    lv_obj_center(label(warnSeg[i], fUnit, TEXT, L(SEG[i])));
    lv_obj_add_event_cb(warnSeg[i], onWarnSeg, LV_EVENT_CLICKED, (void *)(intptr_t)i);
  }
  valWarn = stepRow(settings, 1, Y(534, 278, 434), L("Grens"), &btnWarn[0], &btnWarn[1], onWarnStep, 0, 1);
  warnRow = lv_obj_get_parent(valWarn);
  lv_obj_set_style_text_font(valWarn, &font_b22, 0);
  for (int i = 0; i < 2; ++i)  // ingedrukt houden: snel verder
    lv_obj_add_event_cb(btnWarn[i], onWarnStep, LV_EVENT_LONG_PRESSED_REPEAT, (void *)(intptr_t)i);
  lblWarnSub = label(settings, fSmall, DIM);
  lv_label_set_long_mode(lblWarnSub, LV_LABEL_LONG_WRAP);
  lv_obj_set_width(lblWarnSub, small ? SCR_W - 20 : 340);
  lv_obj_set_style_text_align(lblWarnSub, LV_TEXT_ALIGN_CENTER, 0);
  placeMid(lblWarnSub, 1, Y(594, 340, 486));
  renderWarnSetting();

  // Weergave: wind, temperatuur, afvoer, ALAT en taal op een eigen scherm
  {
    lv_obj_t *b = lv_btn_create(settings);
    styleRoundButton(b, small ? 296 : 340, small ? 50 : 56, BTN);
    lv_obj_set_style_radius(b, small ? 25 : 28, 0);
    lv_obj_set_style_pad_all(b, 0, 0);
    place(b, wide ? 0 : 1, 70, Y(644, 376, 530));
    lv_obj_align(label(b, fUnit, TEXT, L("Weergave")), LV_ALIGN_TOP_MID, 0, wide ? 3 : small ? 5 : 8);
    lv_obj_align(label(b, fSmall, GEAR, L("wind, water, ALAT en taal")), LV_ALIGN_TOP_MID, 0, wide ? 29 : small ? 26 : 30);
    lv_obj_add_event_cb(b, onOpenDisplay, LV_EVENT_CLICKED, nullptr);
  }

  // Wifi, met het ingestelde netwerk eronder (de plaats staat bij het meetpunt)
  {
    lv_obj_t *b = lv_btn_create(settings);
    styleRoundButton(b, small ? 296 : 340, small ? 50 : 56, BTN);
    lv_obj_set_style_radius(b, small ? 25 : 28, 0);
    lv_obj_set_style_pad_all(b, 0, 0);
    place(b, 1, 70, Y(712, 394, 592));
    lv_obj_align(label(b, fUnit, TEXT, "Wifi"), LV_ALIGN_TOP_MID, 0, wide ? 3 : small ? 5 : 8);
    lblWifi = label(b, fSmall, GEAR);
    lv_label_set_long_mode(lblWifi, LV_LABEL_LONG_DOT);
    lv_obj_set_size(lblWifi, 260, lv_font_get_line_height(fSmall));
    lv_obj_set_style_text_align(lblWifi, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_align(lblWifi, LV_ALIGN_TOP_MID, 0, wide ? 29 : small ? 26 : 30);
    lv_obj_add_event_cb(b, onOpenWifi, LV_EVENT_CLICKED, nullptr);
  }
  renderSetup();

  // Uitleg (kleuren, bediening, agger, bronnen)
  lv_obj_t *info = lv_btn_create(settings);
  styleRoundButton(info, wide ? 130 : small ? 150 : 180, wide ? 44 : small ? 42 : 48, BTN);
  lv_obj_set_style_radius(info, 24, 0);
  lv_obj_center(label(info, fUnit, TEXT, L("Uitleg")));
  lv_obj_add_event_cb(info, onOpenInfo, LV_EVENT_CLICKED, nullptr);


  // Bronvermelding onderaan (de gegevens zijn open data; meer in Uitleg)
  lv_obj_t *src = label(settings, fSmall, DIM, wide ? L("Bron: Rijkswaterstaat (open data) · rijkswaterstaatdata.nl")
                                                    : L("Bron: Rijkswaterstaat (open data)\nrijkswaterstaatdata.nl"));
  lv_obj_set_style_text_align(src, LV_TEXT_ALIGN_CENTER, 0);

  if (wide) {
    // Kruisje rechtsboven en Uitleg linksboven, zodat alles op een scherm past
    lv_obj_set_pos(info, 24, 12);
    lv_obj_align(src, LV_ALIGN_BOTTOM_MID, 0, -4);
    lv_obj_clear_flag(settings, LV_OBJ_FLAG_SCROLLABLE);  // alles past
  } else if (small) {
    lv_obj_set_pos(info, (SCR_W - 150) / 2, 656);
    lv_obj_align(src, LV_ALIGN_TOP_MID, 0, 656 + 42 + 12);
    lv_obj_t *pad = box(settings);  // een beetje ruimte onder de bronvermelding
    lv_obj_set_size(pad, 1, 16);
    lv_obj_set_pos(pad, 0, 656 + 42 + 12 + 36);
  } else {
    lv_obj_set_pos(info, 150, 786);
    lv_obj_align(src, LV_ALIGN_TOP_MID, 0, 786 + 48 + 14);
    lv_obj_t *pad = box(settings);  // ruimte onderaan zodat de bronvermelding midden in beeld kan
    lv_obj_set_size(pad, 1, 150);
    lv_obj_set_pos(pad, 0, 850);
  }
  placeClose(settings, onDone);  // als laatste, zodat het kruisje boven de schuivende inhoud ligt
}

lv_obj_t *swatch(lv_obj_t *parent, uint32_t color, bool dashed) {
  lv_obj_t *s = box(parent);
  lv_obj_set_size(s, 16, 3);
  for (int i = 0; i < (dashed ? 2 : 1); ++i) {
    lv_obj_t *d = box(s);
    lv_obj_set_size(d, dashed ? 5 : 16, 3);
    lv_obj_set_pos(d, i * 10, 0);
    lv_obj_set_style_bg_color(d, c(color), 0);
    lv_obj_set_style_bg_opa(d, LV_OPA_COVER, 0);
  }
  return s;
}

}  // namespace

namespace delen {
int alatShift() { return alatOn ? napAboveAlat(currentCode) : 0; }
int display(int nap) { return nap + alatShift(); }
const char *unitShown() { return alatShift() ? "cm ALAT" : unitFor(currentCode); }
}  // namespace delen

void renderSetup() {
  if (!lblWifi) return;
  lv_label_set_text(lblWifi, wifiName()[0] ? wifiName() : L("kiezen"));
  renderStat();  // "1,5 km van Dordrecht"
}

void begin(const char *stationName, double distKm, bool fixedStation, int back, int ahead, int bright,
           const Callbacks &callbacks) {
  hoursBack = back;
  hoursAhead = ahead;
  brightness = bright;
  stationKm = distKm;
  cb = callbacks;
  shown.reset(time(nullptr));  // leeg raster: geen lijnen tot er gegevens zijn
  setLayout();
  if (!tide) tide = new (lv_mem_alloc(sizeof(getij::Period))) getij::Period();
  setCalendarRequest(callbacks.calendarPage);

  lv_obj_t *scr = lv_scr_act();
  lv_obj_set_style_bg_color(scr, c(BG), 0);
  lv_obj_set_style_bg_opa(scr, LV_OPA_COVER, 0);
  lv_obj_clear_flag(scr, LV_OBJ_FLAG_SCROLLABLE);

  // Meetpunt en status
  // De naam staat stil (te lang: afgekapt met ...). Tikken laat hem een keer
  // helemaal voorbij schuiven.
  stationBox = box(scr);
  lv_obj_add_flag(stationBox, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_set_ext_click_area(stationBox, 8);
  lv_obj_add_event_cb(stationBox, onStationTap, LV_EVENT_CLICKED, nullptr);
  lblStation = label(stationBox, fStation, STN, stationName);
  lblStat = label(scr, fSmall, DIM);
  const lv_coord_t stationH = lv_font_get_line_height(fStation);
  if (small) {
    stationW = SCR_W - 98;
    lv_obj_set_size(stationBox, stationW, stationH);
    lv_obj_set_pos(stationBox, 10, 5);
    lv_label_set_long_mode(lblStat, LV_LABEL_LONG_DOT);
    lv_obj_set_size(lblStat, SCR_W - 20, lv_font_get_line_height(fSmall));
    lv_obj_set_pos(lblStat, 10, 25);
  } else if (wide) {
    stationW = 440;
    lv_obj_set_size(stationBox, stationW, stationH);
    lv_obj_set_pos(stationBox, 24, 12);
    lv_obj_set_width(lblStat, 440);
    lv_obj_set_pos(lblStat, 24, 46);
  } else {
    stationW = 290;
    lv_obj_set_size(stationBox, stationW, stationH);
    lv_obj_align(stationBox, LV_ALIGN_TOP_MID, 0, 38);
    lv_obj_set_width(lblStat, 320);
    lv_obj_set_style_text_align(lblStat, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_align(lblStat, LV_ALIGN_TOP_MID, 0, 63);
  }
  stationLabelRest();

  // Groot getal met eenheid en trend
  bigRow = box(scr);
  lv_obj_set_size(bigRow, LV_SIZE_CONTENT, LV_SIZE_CONTENT);
  lv_obj_set_flex_flow(bigRow, LV_FLEX_FLOW_ROW);
  lv_obj_set_flex_align(bigRow, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_set_style_pad_column(bigRow, small ? 6 : 12, 0);
  lblNum = label(bigRow, fBig, TEXT, MINUS);
  lv_obj_set_style_text_letter_space(lblNum, small ? -1 : -2, 0);
  lv_obj_t *unitCol = box(bigRow);
  lv_obj_set_size(unitCol, LV_SIZE_CONTENT, LV_SIZE_CONTENT);
  lv_obj_set_flex_flow(unitCol, LV_FLEX_FLOW_COLUMN);
  lv_obj_set_style_pad_row(unitCol, small ? 0 : 2, 0);
  lblUnit = label(unitCol, small ? fSmall : fUnit, STN, unitShown());
  lblTrend = label(unitCol, small ? fSmall : fUnit, UP);

  // Maan links van het getal
  moonCanvas = lv_canvas_create(scr);
  lv_canvas_set_buffer(moonCanvas, moonBuf, moonSize, moonSize, LV_IMG_CF_TRUE_COLOR);
  if (small) lv_obj_set_pos(moonCanvas, SCR_W - 80, 4);
  else if (wide) lv_obj_set_pos(moonCanvas, SCR_W - 260, 12);
  else lv_obj_set_pos(moonCanvas, 58, 102);
  lv_obj_add_flag(moonCanvas, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_set_ext_click_area(moonCanvas, small ? 10 : 24);
  lv_obj_add_event_cb(moonCanvas, onOpenMoon, LV_EVENT_CLICKED, nullptr);
  lblMoon = label(scr, fSmall, DIM);
  lv_obj_set_style_text_align(lblMoon, wide ? LV_TEXT_ALIGN_LEFT : LV_TEXT_ALIGN_CENTER, 0);
  if (small) lv_obj_add_flag(lblMoon, LV_OBJ_FLAG_HIDDEN);

  // Legenda met actuele waarden
  legend = box(scr);
  lv_obj_set_size(legend, LV_SIZE_CONTENT, LV_SIZE_CONTENT);
  lv_obj_set_flex_flow(legend, LV_FLEX_FLOW_ROW);
  lv_obj_set_flex_align(legend, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_set_style_pad_column(legend, small ? 4 : 6, 0);
  swFcst = swatch(legend, FCST, false);
  lblFcst = label(legend, fLegend, LEG);
  lv_obj_set_style_pad_right(lblFcst, small ? 6 : 10, 0);
  swAstro = swatch(legend, ASTRO, true);
  lblAstro = label(legend, fLegend, LEG);
  lv_obj_set_style_pad_right(lblAstro, small ? 6 : 10, 0);
  lblOpzet = label(legend, fLegend, STN);
  if (small) lv_obj_align(legend, LV_ALIGN_TOP_MID, 0, 101);
  else if (wide) lv_obj_align(legend, LV_ALIGN_TOP_RIGHT, -24, 164);
  else lv_obj_align(legend, LV_ALIGN_TOP_MID, 0, 178);

  // Grafiek
  futureBg = box(scr);
  lv_obj_set_style_bg_color(futureBg, c(0xFFFFFF), 0);
  lv_obj_set_style_bg_opa(futureBg, 10, 0);

  chart = lv_chart_create(scr);
  lv_obj_set_pos(chart, CH_L, CH_T);
  lv_obj_set_size(chart, CH_W, CH_H);
  lv_chart_set_type(chart, LV_CHART_TYPE_LINE);
  lv_obj_set_style_bg_opa(chart, LV_OPA_TRANSP, 0);
  lv_obj_set_style_border_width(chart, 0, 0);
  lv_obj_set_style_pad_all(chart, 0, 0);
  lv_obj_set_style_radius(chart, 0, 0);
  lv_obj_set_style_line_color(chart, c(GRID), LV_PART_MAIN);
  lv_obj_set_style_text_color(chart, c(DIM), LV_PART_TICKS);
  lv_obj_set_style_text_font(chart, fSmall, LV_PART_TICKS);
  lv_obj_set_style_line_opa(chart, LV_OPA_TRANSP, LV_PART_TICKS);  // geen streepjes, wel labels
  lv_obj_set_style_size(chart, 0, LV_PART_INDICATOR);              // geen bolletjes op de punten
  lv_obj_add_event_cb(chart, onChartDraw, LV_EVENT_DRAW_PART_BEGIN, nullptr);
  lv_obj_add_flag(chart, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_add_event_cb(chart, onShortClick, LV_EVENT_SHORT_CLICKED, nullptr);
  lv_obj_add_event_cb(chart, onChartLongPress, LV_EVENT_LONG_PRESSED, nullptr);
  lv_obj_set_ext_click_area(chart, 20);

  // Volgorde = tekenvolgorde: astronomisch onder, meting boven
  series[ASTRONOMISCH] = lv_chart_add_series(chart, c(ASTRO), LV_CHART_AXIS_PRIMARY_Y);
  series[VERWACHTING] = lv_chart_add_series(chart, c(FCST), LV_CHART_AXIS_PRIMARY_Y);
  series[METING] = lv_chart_add_series(chart, c(MEAS), LV_CHART_AXIS_PRIMARY_Y);

  nowLine = lv_line_create(scr);
  lv_obj_set_style_line_color(nowLine, c(TEXT), 0);
  lv_obj_set_style_line_opa(nowLine, LV_OPA_50, 0);
  lv_obj_set_style_line_width(nowLine, 1, 0);
  lv_obj_set_style_line_dash_width(nowLine, 2, 0);
  lv_obj_set_style_line_dash_gap(nowLine, 3, 0);
  lv_obj_clear_flag(nowLine, LV_OBJ_FLAG_CLICKABLE);

  for (int i = 0; i < LEVEL_LINES; ++i) {
    levelLine[i] = lv_line_create(scr);
    lv_obj_set_style_line_width(levelLine[i], 2, 0);
    lv_obj_set_style_line_dash_width(levelLine[i], 6, 0);
    lv_obj_set_style_line_dash_gap(levelLine[i], 4, 0);
    lv_obj_clear_flag(levelLine[i], LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(levelLine[i], LV_OBJ_FLAG_HIDDEN);
    levelLbl[i] = label(scr, fSmall, WARN);
    lv_obj_add_flag(levelLbl[i], LV_OBJ_FLAG_HIDDEN);
  }

  // Cursor na slepen: tijdstip van het grote getal
  cursorLine = lv_line_create(scr);
  lv_obj_set_style_line_color(cursorLine, c(TEXT), 0);
  lv_obj_set_style_line_opa(cursorLine, LV_OPA_80, 0);
  lv_obj_set_style_line_width(cursorLine, 2, 0);
  lv_obj_clear_flag(cursorLine, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_add_flag(cursorLine, LV_OBJ_FLAG_HIDDEN);

  // Knop "Nu" zodra het venster versleept of gezoomd is
  btnNow = lv_btn_create(scr);
  styleRoundButton(btnNow, wide ? 84 : 64, wide ? 40 : 32, BTN);
  lv_obj_set_style_radius(btnNow, wide ? 20 : 16, 0);
  lv_obj_set_style_border_color(btnNow, c(MEAS), 0);
  lv_obj_set_style_border_width(btnNow, 1, 0);
  lv_obj_center(label(btnNow, fUnit, TEXT, L("Nu")));
  if (wide) lv_obj_set_pos(btnNow, CH_L + 8, CH_T + 6);
  else lv_obj_align(btnNow, LV_ALIGN_TOP_MID, 0, CH_T + 4);
  lv_obj_add_event_cb(btnNow, onNowButton, LV_EVENT_CLICKED, nullptr);
  lv_obj_add_flag(btnNow, LV_OBJ_FLAG_HIDDEN);

  dotHalo = box(scr);
  lv_obj_set_size(dotHalo, 18, 18);
  lv_obj_set_style_radius(dotHalo, LV_RADIUS_CIRCLE, 0);
  lv_obj_set_style_bg_color(dotHalo, c(MEAS), 0);
  lv_obj_set_style_bg_opa(dotHalo, 64, 0);
  dotCore = box(scr);
  lv_obj_set_size(dotCore, 10, 10);
  lv_obj_set_style_radius(dotCore, LV_RADIUS_CIRCLE, 0);
  lv_obj_set_style_bg_color(dotCore, c(TEXT), 0);
  lv_obj_set_style_bg_opa(dotCore, LV_OPA_COVER, 0);

  for (int k = 0; k < 2; ++k) edgeLbl[k] = label(scr, fSmall, LEG);
  for (int i = 0; i < MAX_HOUR_LABELS; ++i) {
    hourLbl[i] = label(scr, fSmall, DIM);
    hourTick[i] = box(scr);
    lv_obj_set_size(hourTick[i], 1, 5);
    lv_obj_set_style_bg_color(hourTick[i], c(ZERO), 0);
    lv_obj_set_style_bg_opa(hourTick[i], LV_OPA_COVER, 0);
  }

  // Hoog- en laagwater
  lblSource = label(scr, fSmall, DIM);
  lblExt = label(scr, fExt, LEG);
  if (small) {  // geen plek voor de kalenderknop: een tik op HW en LW opent de getijkalender
    lv_obj_add_flag(lblExt, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_set_ext_click_area(lblExt, 6);
    lv_obj_add_event_cb(lblExt, onOpenCalendar, LV_EVENT_CLICKED, nullptr);
  }
  lv_label_set_recolor(lblExt, true);
  if (small) lv_obj_set_style_text_align(lblExt, LV_TEXT_ALIGN_RIGHT, 0);
  lblAgger = label(scr, fSmall, DIM);
  lblExtra = label(scr, fSmall, LEG);
  lv_label_set_recolor(lblExtra, true);
  lv_obj_add_flag(lblExtra, LV_OBJ_FLAG_HIDDEN);
  // Tik op de regel: details over wind, temperatuur en afvoer
  lv_obj_add_flag(lblExtra, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_set_ext_click_area(lblExtra, small ? 8 : 10);
  lv_obj_add_event_cb(lblExtra, onOpenExtra, LV_EVENT_CLICKED, nullptr);
  lblWind = label(scr, fSmall, LEG);
  lv_label_set_recolor(lblWind, true);
  lv_obj_add_flag(lblWind, LV_OBJ_FLAG_HIDDEN);
  lv_obj_add_flag(lblWind, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_set_ext_click_area(lblWind, small ? 8 : 10);
  lv_obj_add_event_cb(lblWind, onOpenExtra, LV_EVENT_CLICKED, nullptr);

  // Tandwiel
  lv_obj_t *gear = lv_btn_create(scr);
  lv_obj_set_size(gear, wide ? 60 : 48, wide ? 52 : small ? 30 : 40);
  if (small) lv_obj_set_pos(gear, SCR_W - 52, 0);
  else if (wide) lv_obj_set_pos(gear, SCR_W - 72, 8);
  else lv_obj_set_pos(gear, 244, 432);
  if (small) lv_obj_set_ext_click_area(gear, 8);
  lv_obj_set_style_bg_opa(gear, LV_OPA_TRANSP, 0);
  lv_obj_set_style_shadow_width(gear, 0, 0);
  lv_obj_center(label(gear, fGear, GEAR, LV_SYMBOL_SETTINGS));
  lv_obj_add_event_cb(gear, onOpenSettings, LV_EVENT_CLICKED, nullptr);

  // Getijkalender: knopje met een blaadje van een kalender (klein: tik op HW/LW, geen plek)
  if (!small) {
    btnCal = lv_btn_create(scr);
    lv_obj_set_size(btnCal, wide ? 60 : 48, wide ? 52 : 40);
    if (wide) lv_obj_set_pos(btnCal, SCR_W - 332, 8);
    else lv_obj_set_pos(btnCal, 188, 432);
    lv_obj_set_style_bg_opa(btnCal, LV_OPA_TRANSP, 0);
    lv_obj_set_style_shadow_width(btnCal, 0, 0);
    calendarIcon(btnCal, wide ? 26 : 19);
    lv_obj_add_event_cb(btnCal, onOpenCalendar, LV_EVENT_CLICKED, nullptr);
    lv_obj_add_flag(btnCal, LV_OBJ_FLAG_HIDDEN);  // tot er getij is
  }

  buildSettings(scr, stationName, fixedStation);
  renderValue();
  renderChart();
  renderTides();
  renderMoon(time(nullptr));
  renderStat();
}

void setNightMode(int mode) {
  nightMode = mode < NIGHT_OFF || mode > NIGHT_AUTO ? NIGHT_OFF : mode;
  renderNightSetting();
}

void setNightInfo(const char *autoText) {
  strlcpy(nightInfo, autoText ? autoText : "", sizeof(nightInfo));
  renderNightSetting();
}

void setAllStations(bool on) {
  allStations = on;
  if (on) lv_obj_add_state(swAll, LV_STATE_CHECKED);
  else lv_obj_clear_state(swAll, LV_STATE_CHECKED);
}

void setRwsLevels(const int16_t upper[4], int16_t low) {
  for (int k = 0; k < 4; ++k) rwsLevels[k] = upper ? upper[k] : NO_LEVEL;
  rwsLow = upper ? low : NO_LEVEL;
  renderWarnSetting();
  refreshWarning();
}

void nightColors(lv_color_t *px, uint32_t n) {
  // Alles naar rood: helderheid van de kleur in het rode kanaal, groen en blauw uit.
  for (uint32_t i = 0; i < n; ++i) {
    uint16_t v = px[i].full;
    uint32_t r = (v >> 11) & 0x1F, g = (v >> 5) & 0x3F, b = v & 0x1F;
    uint32_t y = (r * 2 * 77 + g * 150 + b * 2 * 29) >> 8;  // 0..63
    px[i].full = (uint16_t)((y >> 1) << 11);
  }
}

void dimColors(lv_color_t *px, uint32_t n, int percent) {
  const uint32_t f = (uint32_t)percent * 256 / 100;
  for (uint32_t i = 0; i < n; ++i) {
    uint16_t v = px[i].full;
    uint32_t r = (((v >> 11) & 0x1F) * f) >> 8, g = (((v >> 5) & 0x3F) * f) >> 8, b = ((v & 0x1F) * f) >> 8;
    px[i].full = (uint16_t)((r << 11) | (g << 5) | b);
  }
}

void setWarnLevel(int cm) {
  warnMode = cm;
  if (isCustom(cm)) customLevel = cm;
  renderWarnSetting();
  refreshWarning();
}

void setHome(double lat, double lon, const char *code) {
  homeLat = lat;
  homeLon = lon;
  strlcpy(selectedCode, code ? code : "", sizeof(selectedCode));
  pickerEnabled = true;
  closePicker();  // open bij een nieuwe plaats: de afstanden kloppen niet meer
  renderPill();
}

void setStation(const char *name, double distKm, bool fixedStation) {
  strlcpy(stationNameBuf, name, sizeof(stationNameBuf));
  stationKm = distKm;
  stationFixed = fixedStation;
  rangeHold = false;
  lv_label_set_text(lblStation, name);
  stationLabelRest();  // een lopende schuifbeweging stoppen
  renderPill();
  viewCustom = false;
  cursorSet = false;
  shown.reset(clockNow ? clockNow : time(nullptr));
  tide->valid = false;  // getij en wind van het vorige meetpunt
  if (btnCal) lv_obj_add_flag(btnCal, LV_OBJ_FLAG_HIDDEN);
  shownExtra = Extra();
  strlcpy(statusText, L("Gegevens ophalen..."), sizeof(statusText));
  statusKind = Status::Info;
  renderValue();
  renderChart();
  renderTides();
  renderStat();
}

void showStatus(const char *text, Status kind) {
  strlcpy(statusText, text, sizeof(statusText));
  statusKind = kind;
  renderStat();
}

void setWindow(int back, int ahead) { applyWindow(back, ahead); }

void showData(const Data &data) {
  shown = data;
  evalWarning();
  if (data.fetchedAt > clockNow) clockNow = data.fetchedAt;
  statusText[0] = 0;
  statusKind = Status::Info;
  renderValue();
  renderChart();
  renderTides();
  renderMoon(data.fetchedAt);
  renderStat();
}

void setStationCode(const char *code) {
  strlcpy(currentCode, code ? code : "", sizeof(currentCode));
  if (lblUnit) lv_label_set_text(lblUnit, unitShown());  // cm NAP, MSL of ALAT
}

void touch(int count, const int16_t *xs, const int16_t *ys) {
  bool mainVisible = settings && lv_obj_has_flag(settings, LV_OBJ_FLAG_HIDDEN) && !picker && !moonScreen && !infoScreen && !setupVisible() && !calendarVisible();
  if (count <= 0) {
    if (g.down && g.kind == Gesture::Swipe) {
      int dx = g.lastX - g.x0, dy = g.lastY - g.y0;
      if (abs(dx) >= (small ? SWIPE_MIN * 3 / 4 : SWIPE_MIN) && abs(dy) * 2 < abs(dx)) stationStep(dx < 0 ? 1 : -1);
    }
    g.down = false;
    if (rangeHold) {  // losgelaten: y-as weer passend bij wat in beeld is
      rangeHold = false;
      renderChart();
    }
    return;
  }
  int x = xs[0], y = ys[0];
  if (!g.down) {  // nieuwe aanraking: waar begint hij?
    g.down = true;
    g.moved = false;
    g.x0 = x;
    g.y0 = y;
    g.start = viewStart;
    g.span = viewSpan;
    bool inChart = x >= CH_L - 30 && x <= CH_R + 20 && y >= CH_T - 20 && y <= CH_B + 30;
    bool inTop = wide    ? (x < SCR_W - 300 && y < 190)
                 : small ? (x < SCR_W - 84 && y < 100)  // naam en getal, niet de maan
                         : (x >= 60 && x < 420 && y >= 20 && y < 175);
    g.kind = !mainVisible ? Gesture::None : inChart ? Gesture::Chart : inTop ? Gesture::Swipe : Gesture::None;
  }
  g.lastX = x;
  g.lastY = y;
  auto update = [] {
    viewCustom = true;
    rangeHold = true;
    renderChart();
    renderValue();
  };
  switch (g.kind) {
    case Gesture::Swipe:
      if (abs(x - g.x0) > 12) g.moved = true;
      break;
    case Gesture::Chart:
    case Gesture::Pinch:
      if (count >= 2) {  // knijpen: zoomen rond het punt tussen de vingers
        double dist = hypot(xs[1] - xs[0], ys[1] - ys[0]);
        if (g.kind != Gesture::Pinch) {
          g.kind = Gesture::Pinch;
          g.moved = true;
          g.dist0 = dist < 20 ? 20 : dist;
          g.span = viewSpan;
          double f = ((xs[0] + xs[1]) / 2.0 - CH_L) / CH_W;
          g.focusFrac = f < 0 ? 0 : f > 1 ? 1 : f;
          g.focusT = viewStart + g.focusFrac * viewSpan;
        } else {
          viewSpan = g.span * g.dist0 / (dist < 1 ? 1 : dist);
          if (viewSpan < MIN_SPAN) viewSpan = MIN_SPAN;
          if (viewSpan > MAX_SPAN) viewSpan = MAX_SPAN;
          // Het tijdstip onder het midden van de vingers blijft onder dat midden:
          // zo zoomt en schuift de grafiek met twee vingers tegelijk.
          double f = ((xs[0] + xs[1]) / 2.0 - CH_L) / CH_W;
          viewStart = g.focusT - f * viewSpan;
          update();
        }
      } else if (g.kind == Gesture::Pinch) {
        g.kind = Gesture::PinchDone;  // een vinger los: niet ineens gaan slepen
      } else {  // één vinger: de cursorlijn naar de vinger verplaatsen
        int dx = x - g.x0;
        if (!g.moved && abs(dx) > 12) g.moved = true;
        if (g.moved) setCursorAt(x);
      }
      break;
    default:
      break;
  }
}

void setExtraParts(int parts) {
  extraParts = parts;
  renderTides();
}

void setAlat(bool on) {
  alatOn = on;
  applyAlat();
}

void showExtra(const Extra &e) {
  shownExtra = e;
  renderTides();
}

void showTide(const getij::Period &p) {
  *tide = p;
  const time_t now = clockNow ? clockNow : time(nullptr);
  if (btnCal) {
    if (tide->valid && tide->count) lv_obj_clear_flag(btnCal, LV_OBJ_FLAG_HIDDEN);
    else lv_obj_add_flag(btnCal, LV_OBJ_FLAG_HIDDEN);
  }
  renderMoon(now);
  showCalendarPage(*tide);  // staat de kalender open te wachten op de eerste bladzijde
}

void tick(time_t now) {
  clockNow = now;
  if (subRotates() && lv_tick_get() - subSwitchAt >= 6000) {
    subSwitchAt = lv_tick_get();
    ++subTurn;
    renderSubLine();
  }
  if (toastUntil && lv_tick_get() >= toastUntil) toastUntil = 0;
  static time_t tidesAt = 0;  // hoog- en laagwater dat voorbij is, vervangen (ook zonder internet)
  if (now / 60 != tidesAt / 60) {
    tidesAt = now;
    renderTides();
  }
  renderStat();
  renderMoon(now);
}

}  // namespace ui
