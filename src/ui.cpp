// Scherm volgens de mockup "Waterstand rond scherm":
//   meetpunt en status bovenaan, groot getal met trend, legenda met actuele
//   verwachting/astro/opzet, grafiek (x 82-408, y 214-370), eerstvolgend HW/LW
//   onderaan en een tandwiel voor de instellingen.
// Bediening: tik op de grafiek = volgend zoomniveau, lang drukken = zelf instellen.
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

#include <lvgl.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <strings.h>
#include <time.h>

#include "fonts/fonts.h"
#include "astro.h"

namespace ui {

using namespace waterdata;

namespace {

// ---- Kleuren (uit de mockup) ------------------------------------------------------
lv_color_t c(uint32_t hex) { return lv_color_hex(hex); }
const uint32_t BG = 0x061018, TEXT = 0xEAF2F6, STN = 0x9FB2C0, DIM = 0x6F8494, LEG = 0xC8D6DF;
const uint32_t WARN = 0xF6C04F, ERR = 0xFF7A6B, UP = 0x5EE0A0, DOWN = 0x7CC8FF;
const uint32_t MEAS = 0x38BDF8, FCST = 0xFF7A59, ASTRO = 0x8A9AA8;
const uint32_t GRID = 0x162A38, ZERO = 0x3A5466, BTN = 0x13293A, BTN_PR = 0x1E4560, DONE = 0x0A6E9C,
               GEAR = 0x8FA6B6;

// ---- Maten -------------------------------------------------------------------------
// Grafiek; voor het brede scherm aangepast in setLayout().
int CH_L = 82, CH_R = 408, CH_T = 214, CH_B = 370;
int CH_W = CH_R - CH_L, CH_H = CH_B - CH_T;
int SCR_W = 480, SCR_H = 480;
bool wide = false;   // breed rechthoekig scherm
bool small = false;  // klein liggend scherm (320x240)
int hourDy = 7;      // afstand van de uurlabels onder de grafiek
constexpr int MAX_HOUR_LABELS = 16;
// Instellingen: twee kolommen op het brede scherm, een op het ronde. De maten in
// buildSettings zijn die van het ronde scherm (kolom vanaf x = 70, 340 breed).
int colX[2] = {70, 70}, colDy[2] = {0, 0};
int Y(int roundY, int wideY, int smallY = -1);

// Lettertypes; op het brede scherm groter (de pixels zijn daar kleiner en het
// scherm staat verder weg).
const lv_font_t *fSmall = &font_m14;     // status, aslabels, agger, maan
const lv_font_t *fLegend = &font_sb15;   // legenda, namen in de lijst
const lv_font_t *fUnit = &font_sb16;     // cm NAP, trend, knoppen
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
constexpr int WARN_MIN = 50, WARN_FIRST = 200, WARN_MAX = 500;  // waarschuwingsniveau in cm NAP

// Vaste zoomniveaus (uren terug, uren vooruit) voor een korte tik.
const int PRESETS[][2] = {{3, 3}, {6, 6}, {12, 12}, {24, 24}};
constexpr int PRESET_COUNT = sizeof(PRESETS) / sizeof(PRESETS[0]);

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
int rangeLo = -100, rangeHi = 100;
int nowIndex = 0;  // index van "nu" binnen de punten van de grafiek

// ---- Objecten ----------------------------------------------------------------------
lv_obj_t *lblStation, *lblStat, *lblNum, *lblTrend, *bigRow;
lv_obj_t *legend, *lblFcst, *lblAstro, *lblOpzet;
lv_obj_t *chart, *futureBg, *nowLine, *dotHalo, *dotCore;
lv_point_t nowLinePts[2];
lv_chart_series_t *series[SERIES_COUNT];
lv_obj_t *hourLbl[MAX_HOUR_LABELS], *hourTick[MAX_HOUR_LABELS];
lv_obj_t *lblExt, *lblAgger;
lv_obj_t *swFcst, *swAstro;  // kleurvakjes in de legenda
lv_obj_t *moonCanvas, *lblMoon;
lv_color_t moonBuf[MOON_MAX * MOON_MAX];
lv_obj_t *pillTitle, *pillSub, *picker, *pickerList = nullptr, *pickerSortLbl = nullptr;
lv_obj_t *swNight, *swAll, *lblNightSub, *lblWarnSub, *valWarn, *btnWarn[2], *warnLine;
lv_point_t warnLinePts[2];
bool nightMode = false;
bool allStations = false;  // ook meetpunten met alleen een meting
int warnMode = -1;     // -1 = grenzen van Rijkswaterstaat, 0 = uit, anders eigen niveau (cm NAP)
int16_t rwsLevels[4] = {0, 0, 0, 0};  // licht verhoogd, verhoogd, hoogwater, extreem
int activeLevel = 0;   // getoond niveau (0 = niets te melden)
int activeClass = -1;  // klasse van Rijkswaterstaat, of -1 voor een eigen niveau
const char *const CLASS_NAMES[4] = {"Licht verhoogd", "Verhoogde waterstand", "Hoogwater", "Extreem hoogwater"};
const uint32_t CLASS_COLORS[4] = {0xF6C04F, 0xFF9F43, 0xFF7A6B, 0xFF5A5A};
uint32_t warnColor() { return activeClass >= 0 ? CLASS_COLORS[activeClass] : 0xFF7A6B; }
Exceedance warn;
double homeLat = 0, homeLon = 0;
bool pickerEnabled = false;
char selectedCode[48] = "";
char stationNameBuf[64] = "";
bool stationFixed = false;
lv_obj_t *settings, *valBack, *valAhead, *btnMinus[2], *btnPlus[2], *slBright;

// ---- Hulpfuncties ------------------------------------------------------------------
const char *MINUS = "\xE2\x88\x92";  // echt minteken (U+2212)
const char *DOT = "\xC2\xB7";        // middenpunt

// "+12", "−5" of "0"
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

// Afstand met decimale komma: "1,5" of "22"
void fmtKm(double km, char *buf, size_t len) {
  snprintf(buf, len, km < 10 ? "%.1f" : "%.0f", km);
  for (char *p = buf; *p; ++p)
    if (*p == '.') *p = ',';
}

lv_obj_t *label(lv_obj_t *parent, const lv_font_t *font, uint32_t color, const char *text = "") {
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

int valueAt(Series s, int slot) {
  if (slot < 0 || slot >= GRID_SLOTS) return NO_VALUE;
  return shown.values[s][slot];
}

int lastSlot() {
  if (shown.lastMeasurement == NO_VALUE) return -1;
  return (int)((shown.lastMeasurementTime - shown.gridStart + SLOT_SECONDS / 2) / SLOT_SECONDS);
}

// ---- Statusregel -------------------------------------------------------------------
void renderStat() {
  char buf[96];
  uint32_t color = DIM;
  time_t now = clockNow;
  if (toastUntil && lv_tick_get() < toastUntil) {
    strlcpy(buf, toastText, sizeof(buf));
  } else if (statusKind != Status::Info || !shown.valid || shown.lastMeasurement == NO_VALUE) {
    strlcpy(buf, statusText[0] ? statusText : (shown.valid ? "geen actuele meting" : ""), sizeof(buf));
    color = statusKind == Status::Error ? ERR : statusKind == Status::Warning ? WARN : DIM;
  } else if (activeLevel) {
    char lvl[12], pk[12], t[8], what[32];
    fmtSigned(lvl, sizeof(lvl), activeLevel);
    fmtSigned(pk, sizeof(pk), warn.peak);
    fmtClock(warn.time, t, sizeof(t));
    if (activeClass >= 0) strlcpy(what, CLASS_NAMES[activeClass], sizeof(what));
    else snprintf(what, sizeof(what), "Boven %s", lvl);
    if (warn.active) snprintf(buf, sizeof(buf), "%s %s max %s", what, DOT, pk);
    else snprintf(buf, sizeof(buf), "%s om %s %s max %s", what, t, DOT, pk);
    color = warnColor();
  } else {
    char t[8];
    fmtClock(shown.lastMeasurementTime, t, sizeof(t));
    long ageMin = (long)((now - shown.lastMeasurementTime) / 60);
    if (now > 1700000000 && ageMin > 25) {
      snprintf(buf, sizeof(buf), "Data van %s %s %ld min oud", t, DOT, ageMin);
      color = WARN;
    } else {
      if (stationKm > 0) {
        char km[16];
        fmtKm(stationKm, km, sizeof(km));
        snprintf(buf, sizeof(buf), "%s %s %s km", t, DOT, km);
      } else {
        snprintf(buf, sizeof(buf), "gemeten om %s", t);
      }
    }
  }
  lv_obj_set_style_text_color(lblStat, c(color), 0);
  lv_label_set_text(lblStat, buf);
}

// ---- Groot getal, trend en legenda --------------------------------------------------
void renderValue() {
  char buf[24];
  int last = lastSlot();
  if (!shown.valid || last < 0) {
    lv_label_set_text(lblNum, MINUS);
    lv_label_set_text(lblTrend, "");
  } else {
    fmtSigned(buf, sizeof(buf), shown.lastMeasurement);
    lv_label_set_text(lblNum, buf);
    int prev = valueAt(METING, last - SLOTS_PER_HOUR);
    if (prev != NO_VALUE) {
      int rate = shown.lastMeasurement - prev;  // cm per uur
      const char *arrow = rate > 0 ? "\xE2\x86\x91" : rate < 0 ? "\xE2\x86\x93" : "\xE2\x86\x92";
      lv_label_set_text_fmt(lblTrend, "%s %d cm/u", arrow, rate < 0 ? -rate : rate);
      lv_obj_set_style_text_color(lblTrend, c(rate >= 0 ? UP : DOWN), 0);
    } else {
      lv_label_set_text(lblTrend, "");
    }
  }
  if (small) lv_obj_set_pos(bigRow, 6, 40);
  else if (wide) lv_obj_set_pos(bigRow, 20, 70);
  else lv_obj_align(bigRow, LV_ALIGN_TOP_MID, 0, 72);

  // Legenda met de waarden van nu (verborgen zonder gegevens)
  if (shown.valid) lv_obj_clear_flag(legend, LV_OBJ_FLAG_HIDDEN);
  else lv_obj_add_flag(legend, LV_OBJ_FLAG_HIDDEN);
  int f = valueAt(VERWACHTING, NOW_SLOT);
  int a = valueAt(ASTRONOMISCH, NOW_SLOT);
  char v[16];
  if (f != NO_VALUE) fmtSigned(v, sizeof(v), f);
  else strlcpy(v, "?", sizeof(v));
  lv_label_set_text_fmt(lblFcst, "Verwacht %s", v);
  if (a != NO_VALUE) fmtSigned(v, sizeof(v), a);
  else strlcpy(v, "?", sizeof(v));
  lv_label_set_text_fmt(lblAstro, "Astro %s", v);
  // Reeksen die dit meetpunt niet levert niet in de legenda
  lv_obj_t *items[2][2] = {{swFcst, lblFcst}, {swAstro, lblAstro}};
  for (int k = 0; k < 2; ++k)
    for (lv_obj_t *o : items[k]) {
      if (shown.hasSeries(k == 0 ? VERWACHTING : ASTRONOMISCH)) lv_obj_clear_flag(o, LV_OBJ_FLAG_HIDDEN);
      else lv_obj_add_flag(o, LV_OBJ_FLAG_HIDDEN);
    }
  int aLast = valueAt(ASTRONOMISCH, last);
  if (last >= 0 && aLast != NO_VALUE) {
    fmtSigned(v, sizeof(v), shown.lastMeasurement - aLast);
    lv_label_set_text_fmt(lblOpzet, "opzet %s", v);
  } else if (shown.valid && !shown.hasSeries(VERWACHTING) && !shown.hasSeries(ASTRONOMISCH)) {
    lv_label_set_text(lblOpzet, "alleen meting, geen verwachting");
  } else {
    lv_label_set_text(lblOpzet, "");
  }
}

// ---- Grafiek -------------------------------------------------------------------------
int yFor(int value) { return CH_B - (int)lround((double)(value - rangeLo) * CH_H / (rangeHi - rangeLo)); }

void renderChart() {
  int first = NOW_SLOT - hoursBack * SLOTS_PER_HOUR;
  int count = (hoursBack + hoursAhead) * SLOTS_PER_HOUR + 1;
  // Bij meer punten dan pixels tekent LVGL alleen verticale streepjes (zonder
  // onze opmaak); dan om de 20 minuten een punt nemen. Komt alleen voor op het
  // kleine scherm bij een groot venster.
  int thin = count >= CH_W ? 2 : 1;
  int points = (count - 1) / thin + 1;
  nowIndex = hoursBack * SLOTS_PER_HOUR / thin;
  auto xFor = [&](int idx) { return CH_L + (int)lround((double)idx * CH_W / (count - 1)); };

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
  bool showWarn = activeLevel != 0;
  if (showWarn && activeLevel > hi) hi = activeLevel;
  int step = (hi - lo) > (small ? 150 : 250) ? 100 : 50;  // klein scherm: minder aslabels
  rangeLo = (int)floor((lo - 10) / (double)step) * step;
  rangeHi = (int)ceil((hi + 10) / (double)step) * step;
  int ticks = (rangeHi - rangeLo) / step + 1;

  lv_chart_set_point_count(chart, points);
  static int16_t thinned[SERIES_COUNT][GRID_SLOTS / 2 + 1];
  for (int s = 0; s < SERIES_COUNT; ++s) {
    if (thin == 1) {
      lv_chart_set_ext_y_array(chart, series[s], (lv_coord_t *)&shown.values[s][first]);
      continue;
    }
    for (int i = 0; i < points; ++i) thinned[s][i] = shown.values[s][first + i * thin];
    lv_chart_set_ext_y_array(chart, series[s], (lv_coord_t *)thinned[s]);
  }
  lv_chart_set_range(chart, LV_CHART_AXIS_PRIMARY_Y, rangeLo, rangeHi);
  if (showWarn) {
    int y = yFor(activeLevel);
    lv_obj_set_style_line_color(warnLine, c(warnColor()), 0);
    warnLinePts[0] = {(lv_coord_t)CH_L, (lv_coord_t)y};
    warnLinePts[1] = {(lv_coord_t)CH_R, (lv_coord_t)y};
    lv_line_set_points(warnLine, warnLinePts, 2);
    lv_obj_clear_flag(warnLine, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_obj_add_flag(warnLine, LV_OBJ_FLAG_HIDDEN);
  }
  lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_Y, 8, 0, ticks, 1, true, 60);
  lv_chart_set_div_line_count(chart, ticks, 0);
  lv_chart_refresh(chart);

  // Toekomst iets lichter, stippellijn op "nu"
  int nowX = xFor(hoursBack * SLOTS_PER_HOUR);
  lv_obj_set_pos(futureBg, nowX, CH_T);
  lv_obj_set_size(futureBg, CH_R - nowX, CH_H);
  nowLinePts[0] = {(lv_coord_t)nowX, (lv_coord_t)(CH_T - 6)};
  nowLinePts[1] = {(lv_coord_t)nowX, (lv_coord_t)CH_B};
  lv_line_set_points(nowLine, nowLinePts, 2);

  // Punt op de laatste meting
  int last = lastSlot();
  if (shown.valid && last >= first && last < first + count) {
    int x = xFor(last - first), y = yFor(shown.lastMeasurement);
    lv_obj_set_pos(dotHalo, x - 9, y - 9);
    lv_obj_set_pos(dotCore, x - 5, y - 5);
    lv_obj_clear_flag(dotHalo, LV_OBJ_FLAG_HIDDEN);
    lv_obj_clear_flag(dotCore, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_obj_add_flag(dotHalo, LV_OBJ_FLAG_HIDDEN);
    lv_obj_add_flag(dotCore, LV_OBJ_FLAG_HIDDEN);
  }

  // Uurlabels onder de grafiek
  int span = hoursBack + hoursAhead;
  int hourStep = span <= 4 ? 1 : span <= 10 ? 2 : span <= 16 ? 3 : span <= 24 ? 4 : span <= 36 ? 6 : 8;
  if (wide || small) {  // een label per ongeveer 64 (klein: 50) pixels
    const int steps[] = {1, 2, 3, 4, 6, 8, 12};
    for (int st : steps) {
      hourStep = st;
      if (span / st <= CH_W / (small ? 50 : 64)) break;
    }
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
      if (x < CH_L + 14 || x > CH_R - 14) continue;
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
    bool aboveWarn = activeLevel && dsc->p1 && dsc->p2 && LV_MIN(dsc->p1->y, dsc->p2->y) < yFor(activeLevel);
    if (aboveWarn && ser != series[ASTRONOMISCH]) ld->color = c(warnColor());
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
      bool past = (int)dsc->id < nowIndex;
      ld->width = past ? 2 : 3;
      ld->opa = past ? 90 : LV_OPA_COVER;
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
    dsc->line_dsc->color = c(value == 0 ? ZERO : GRID);
    dsc->line_dsc->width = 1;
    return;
  }

  if (dsc->part == LV_PART_TICKS && dsc->type == LV_CHART_DRAW_PART_TICK_LABEL && dsc->text) {
    fmtSigned(dsc->text, dsc->text_length, dsc->value);
  }
}

// ---- Hoog- en laagwater ---------------------------------------------------------------
void renderTides() {
  if (!shown.valid) {
    lv_label_set_text(lblExt, "");
    lv_obj_add_flag(lblAgger, LV_OBJ_FLAG_HIDDEN);
    return;
  }
  TideInfo ti = nextTides(shown, shown.fetchedAt);
  char hw[48] = "", lw[48] = "", t[8], v[12];
  if (ti.hw.valid) {
    fmtClock(ti.hw.time, t, sizeof(t));
    fmtSigned(v, sizeof(v), ti.hw.value);
    snprintf(hw, sizeof(hw), "#6F8494 HW# %s %s", t, v);
  }
  if (ti.lw.valid) {
    fmtClock(ti.lw.time, t, sizeof(t));
    fmtSigned(v, sizeof(v), ti.lw.value);
    snprintf(lw, sizeof(lw), "#6F8494 LW# %s %s", t, v);
  }
  char sep[16];
  if (small) strlcpy(sep, "\n", sizeof(sep));  // onder elkaar, rechts naast het getal
  else snprintf(sep, sizeof(sep), "  %s  ", DOT);
  lv_label_set_text_fmt(lblExt, "%s%s%s", hw, (hw[0] && lw[0]) ? sep : "", lw);

  if (small) {
    lv_obj_align(lblExt, LV_ALIGN_TOP_RIGHT, -10, 44);
    if (ti.agger && ti.lw2.valid) {
      fmtClock(ti.lw2.time, t, sizeof(t));
      lv_label_set_text_fmt(lblAgger, "agger %s %s %s", DOT, ti.lw2.time > ti.lw.time ? "2e" : "1e was", t);
      lv_obj_align(lblAgger, LV_ALIGN_TOP_RIGHT, -10, 82);
      lv_obj_clear_flag(lblAgger, LV_OBJ_FLAG_HIDDEN);
    } else {
      lv_obj_add_flag(lblAgger, LV_OBJ_FLAG_HIDDEN);
    }
    return;
  }

  if (ti.agger && ti.lw2.valid) {
    fmtClock(ti.lw2.time, t, sizeof(t));
    fmtSigned(v, sizeof(v), ti.lw2.value);
    if (ti.lw2.time > ti.lw.time)
      lv_label_set_text_fmt(lblAgger, "agger %s 2e laagwater %s %s", DOT, t, v);
    else
      lv_label_set_text_fmt(lblAgger, "agger %s 1e laagwater was %s %s", DOT, t, v);
    lv_obj_clear_flag(lblAgger, LV_OBJ_FLAG_HIDDEN);
    if (wide) {
      lv_obj_align(lblExt, LV_ALIGN_TOP_RIGHT, -24, 70);
      lv_obj_align(lblAgger, LV_ALIGN_TOP_RIGHT, -24, 102);
    } else {
      lv_obj_align(lblExt, LV_ALIGN_TOP_MID, 0, 394);
      lv_obj_align(lblAgger, LV_ALIGN_TOP_MID, 0, 415);
    }
  } else {
    lv_obj_add_flag(lblAgger, LV_OBJ_FLAG_HIDDEN);
    if (wide) lv_obj_align(lblExt, LV_ALIGN_TOP_RIGHT, -24, 84);
    else lv_obj_align(lblExt, LV_ALIGN_TOP_MID, 0, 402);
  }
}

// ---- Maan ---------------------------------------------------------------------------------
// Hoogste niveau dat de meting of de verwachting haalt.
void evalWarning() {
  warn = Exceedance();
  activeLevel = 0;
  activeClass = -1;
  if (warnMode > 0) {
    Exceedance e = checkLevel(shown, warnMode);
    if (e.active || e.expected) {
      warn = e;
      activeLevel = warnMode;
    }
  } else if (warnMode < 0) {
    for (int k = 3; k >= 0; --k) {
      if (!rwsLevels[k]) continue;
      Exceedance e = checkLevel(shown, rwsLevels[k]);
      if (e.active || e.expected) {
        warn = e;
        activeLevel = rwsLevels[k];
        activeClass = k;
        break;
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
      }
      lv_canvas_set_px_color(canvas, x, y, col);
    }
  }
}

void renderMoon(time_t now) {
  double phase = moonPhase(now);
  drawMoon(moonCanvas, moonSize, phase);
  if (small) return;  // geen tekst naast de kleine maan; tik voor alles over zon en maan
  int sn = springNeap(now);
  lv_label_set_text_fmt(lblMoon, "%d%%%s", (int)lround(moonIllumination(phase) * 100),
                        sn > 0 ? "\nspringtij" : sn < 0 ? "\ndoodtij" : "");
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

// "Zon  op 08:27  onder 16:33", gecentreerd
void timeRow(lv_obj_t *parent, int y, const char *what, astro::RiseSet rs) {
  char r[8] = "\xE2\x80\x93", st[8] = "\xE2\x80\x93";  // en-dash als het die dag niet gebeurt
  if (rs.rise) fmtClock(rs.rise, r, sizeof(r));
  if (rs.set) fmtClock(rs.set, st, sizeof(st));
  lv_obj_t *l = label(parent, &font_sb16, TEXT);
  lv_label_set_recolor(l, true);
  lv_label_set_text_fmt(l, "#9FB2C0 %s#   #6F8494 op# %s   #6F8494 onder# %s", what, r, st);
  lv_obj_align(l, LV_ALIGN_TOP_MID, 0, y);
}

// Plaatsen op het scherm "Zon en maan": op het ronde (en brede) scherm in een
// vak van 480x480, op het kleine scherm compacter op 320x240.
struct MoonLayout {
  int page, title, sunY, moonY;
  int bigX, bigY, big;        // grote maan
  int txtX, txtW, nameY, pctY;  // naam en percentage onder de maan
  int clkX, clkY, clk;        // getijklok
  int stateX, stateY, daysY;  // springtij/doodtij onder de klok (x = midden)
  int dot1X, dot1Y, dot2X, dot2Y;
  int hintY;
};
const MoonLayout MOON_BIG = {480, 44, 86, 112, 96, 164, 96, 54, 180, 272, 294, 262, 156, 132,
                             328, 316, 338, 160, 386, 262, 386, 418};
const MoonLayout MOON_SMALL = {0, -1, 4, 26, 46, 62, 68, 0, 160, 136, 156, 182, 64, 100,
                               232, 186, 204, 20, 190, 20, 210, 221};

void onOpenMoon(lv_event_t *) {
  if (moonScreen) return;
  time_t now = clockNow ? clockNow : time(nullptr);
  double phase = moonPhase(now);
  const MoonLayout &L = small ? MOON_SMALL : MOON_BIG;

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
  lv_obj_set_size(page, L.page ? L.page : SCR_W, L.page ? L.page : SCR_H);
  lv_obj_center(page);
  if (L.title >= 0) lv_obj_align(label(page, &font_b22, TEXT, "Zon en maan"), LV_ALIGN_TOP_MID, 0, L.title);

  // Op- en ondergang (alleen met een bekende locatie)
  astro::RiseSet sun = astro::sun(now, homeLat, homeLon);
  astro::RiseSet mn = astro::moon(now, homeLat, homeLon);
  timeRow(page, L.sunY, "Zon", sun);
  timeRow(page, L.moonY, "Maan", mn);

  // Maanfase groot, met naam en percentage
  bigMoonBuf = (lv_color_t *)lv_mem_alloc(L.big * L.big * sizeof(lv_color_t));
  if (bigMoonBuf) {
    lv_obj_t *cv = lv_canvas_create(page);
    lv_canvas_set_buffer(cv, bigMoonBuf, L.big, L.big, LV_IMG_CF_TRUE_COLOR);
    lv_obj_set_pos(cv, L.bigX, L.bigY);
    drawMoon(cv, L.big, phase);
  }
  lv_obj_t *pn = label(page, &font_sb16, TEXT, astro::phaseName(phase));
  lv_obj_set_width(pn, L.txtW);
  lv_obj_set_style_text_align(pn, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_pos(pn, L.txtX, L.nameY);
  lv_obj_t *pc = label(page, &font_m14, DIM);
  lv_label_set_text_fmt(pc, "%d%% verlicht", (int)lround(moonIllumination(phase) * 100));
  lv_obj_set_width(pc, L.txtW);
  lv_obj_set_style_text_align(pc, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_pos(pc, L.txtX, L.pctY);

  // Getijklok: wijzer op de maanfase; nieuwe maan boven, volle maan onder.
  // Gekleurde stukken: springtij (1-4 dagen na nieuwe/volle maan) en doodtij
  // (1-4 dagen na een kwartier).
  const int CLK = L.clk;
  lv_obj_t *meter = lv_meter_create(page);
  lv_obj_remove_style_all(meter);
  lv_obj_set_size(meter, CLK, CLK);
  lv_obj_set_pos(meter, L.clkX, L.clkY);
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
  lv_obj_t *tn = label(page, &font_m14, DIM, "nieuw");
  lv_obj_align_to(tn, meter, LV_ALIGN_OUT_TOP_MID, 0, small ? 0 : -2);
  lv_obj_t *tv = label(page, &font_m14, DIM, "vol");
  lv_obj_align_to(tv, meter, LV_ALIGN_OUT_BOTTOM_MID, 0, small ? 0 : 2);

  // Uitleg onder de klok
  int sn = springNeap(now);
  // Tot het begin van de volgende periode (een dag na de maanfase)
  const double lag = perDay / 360;
  double toSpring = fmin(daysUntil(phase, lag), daysUntil(phase, 0.5 + lag));
  double toNeap = fmin(daysUntil(phase, 0.25 + lag), daysUntil(phase, 0.75 + lag));
  lv_obj_t *st = label(page, &font_sb16, sn > 0 ? MEAS : sn < 0 ? LEG : TEXT,
                       sn > 0 ? "Springtij" : sn < 0 ? "Doodtij" : (toSpring < toNeap ? "Naar springtij" : "Naar doodtij"));
  lv_obj_t *sd = label(page, &font_m14, DIM);
  int days = (int)lround(sn > 0 ? toNeap : sn < 0 ? toSpring : fmin(toSpring, toNeap));
  const char *what = sn > 0 ? "doodtij" : sn < 0 ? "springtij" : (toSpring < toNeap ? "springtij" : "doodtij");
  if (days <= 1) lv_label_set_text_fmt(sd, "%s over 1 dag", what);
  else lv_label_set_text_fmt(sd, "%s over %d dagen", what, days);
  lv_obj_set_pos(st, 0, 0);
  lv_obj_update_layout(st);
  lv_obj_update_layout(sd);
  lv_obj_set_pos(st, L.stateX - lv_obj_get_width(st) / 2, L.stateY);
  lv_obj_set_pos(sd, L.stateX - lv_obj_get_width(sd) / 2, L.daysY);

  lv_obj_t *hint = label(page, &font_m14, DIM, "springtij");
  lv_obj_t *hint2 = label(page, &font_m14, DIM, "doodtij");
  lv_obj_t *dot1 = box(page), *dot2 = box(page);
  lv_obj_t *dots[2] = {dot1, dot2};
  for (lv_obj_t *d : dots) {
    lv_obj_set_size(d, 14, 4);
    lv_obj_set_style_bg_opa(d, LV_OPA_COVER, 0);
  }
  lv_obj_set_style_bg_color(dot1, c(MEAS), 0);
  lv_obj_set_style_bg_color(dot2, c(ASTRO), 0);
  lv_obj_set_pos(dot1, L.dot1X, L.dot1Y);
  lv_obj_set_pos(hint, L.dot1X + 20, L.dot1Y - 8);
  lv_obj_set_pos(dot2, L.dot2X, L.dot2Y);
  lv_obj_set_pos(hint2, L.dot2X + 20, L.dot2Y - 8);

  lv_obj_t *back = label(page, &font_m14, DIM, "tik om terug te gaan");
  if (small) lv_obj_set_pos(back, 104, L.hintY);
  else lv_obj_align(back, LV_ALIGN_TOP_MID, 0, L.hintY);
}

// ---- Instellingen ---------------------------------------------------------------------------
void renderSettings() {
  lv_label_set_text_fmt(valBack, "%d u", hoursBack);
  lv_label_set_text_fmt(valAhead, "%d u", hoursAhead);
  int vals[2] = {hoursBack, hoursAhead};
  for (int i = 0; i < 2; ++i) {
    if (vals[i] <= 1) lv_obj_add_state(btnMinus[i], LV_STATE_DISABLED);
    else lv_obj_clear_state(btnMinus[i], LV_STATE_DISABLED);
    if (vals[i] >= MAX_HOURS) lv_obj_add_state(btnPlus[i], LV_STATE_DISABLED);
    else lv_obj_clear_state(btnPlus[i], LV_STATE_DISABLED);
  }
}

void applyWindow(int back, int ahead) {
  hoursBack = back < 1 ? 1 : back > MAX_HOURS ? MAX_HOURS : back;
  hoursAhead = ahead < 1 ? 1 : ahead > MAX_HOURS ? MAX_HOURS : ahead;
  renderSettings();
  renderChart();
}

void toast(const char *text) {
  strlcpy(toastText, text, sizeof(toastText));
  toastUntil = lv_tick_get() + 2500;
  renderStat();
}

void onShortClick(lv_event_t *) {
  int next = 0;
  for (int i = 0; i < PRESET_COUNT; ++i)
    if (PRESETS[i][0] == hoursBack && PRESETS[i][1] == hoursAhead) next = (i + 1) % PRESET_COUNT;
  applyWindow(PRESETS[next][0], PRESETS[next][1]);
  char buf[48];
  snprintf(buf, sizeof(buf), "%d uur terug %s %d uur vooruit", hoursBack, DOT, hoursAhead);
  toast(buf);
  if (cb.windowChanged) cb.windowChanged(hoursBack, hoursAhead);
}

void onOpenSettings(lv_event_t *) {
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

void renderWarnSetting() {
  if (warnMode == 0) {
    lv_label_set_text(valWarn, "uit");
  } else if (warnMode < 0) {
    lv_label_set_text(valWarn, "RWS");
  } else {
    char v[16];
    fmtSigned(v, sizeof(v), warnMode);
    lv_label_set_text(valWarn, v);
  }
  lv_label_set_text(lblWarnSub, warnMode < 0 ? "grenzen van Rijkswaterstaat voor dit meetpunt"
                                : warnMode > 0 ? "eigen grens in cm NAP" : "geen waarschuwing");
  if (warnMode == 0) lv_obj_add_state(btnWarn[0], LV_STATE_DISABLED);
  else lv_obj_clear_state(btnWarn[0], LV_STATE_DISABLED);
  if (warnMode >= WARN_MAX) lv_obj_add_state(btnWarn[1], LV_STATE_DISABLED);
  else lv_obj_clear_state(btnWarn[1], LV_STATE_DISABLED);
}

void refreshWarning();

void onWarnStep(lv_event_t *e) {
  bool up = (intptr_t)lv_event_get_user_data(e);
  // Volgorde: uit, RWS, 50 ... 500 cm
  if (warnMode == 0) warnMode = up ? -1 : 0;
  else if (warnMode < 0) warnMode = up ? WARN_FIRST : 0;
  else warnMode += up ? 10 : -10;
  if (warnMode > 0 && warnMode < WARN_MIN) warnMode = -1;
  if (warnMode > WARN_MAX) warnMode = WARN_MAX;
  renderWarnSetting();
  refreshWarning();
  if (cb.warnLevelChanged) cb.warnLevelChanged(warnMode);
}

void onAllToggle(lv_event_t *e) {
  allStations = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
  if (cb.allStationsChanged) cb.allStationsChanged(allStations);
}

void onNightToggle(lv_event_t *e) {
  nightMode = lv_obj_has_state(lv_event_get_target(e), LV_STATE_CHECKED);
  if (cb.nightModeChanged) cb.nightModeChanged(nightMode);
}

void onBrightness(lv_event_t *e) {
  brightness = lv_slider_get_value(lv_event_get_target(e));
  if (cb.brightnessChanged) cb.brightnessChanged(brightness);
}

void styleRoundButton(lv_obj_t *b, int w, int h, uint32_t bg) {
  lv_obj_set_size(b, w, h);
  lv_obj_set_style_radius(b, LV_RADIUS_CIRCLE, 0);
  lv_obj_set_style_bg_color(b, c(bg), 0);
  lv_obj_set_style_bg_color(b, c(BTN_PR), LV_STATE_PRESSED);
  lv_obj_set_style_bg_opa(b, LV_OPA_30, LV_STATE_DISABLED);
  lv_obj_set_style_shadow_width(b, 0, 0);
}

void renderPill() {
  lv_label_set_text(pillTitle, stationFixed ? "Meetpunt: vast" : "Meetpunt: automatisch");
  char km[16];
  fmtKm(stationKm, km, sizeof(km));
  if (stationKm > 0)
    lv_label_set_text_fmt(pillSub, "%s %s %s km", stationNameBuf, DOT, km);
  else
    lv_label_set_text(pillSub, stationNameBuf);
}

// ---- Meetpunt kiezen -------------------------------------------------------------------------
void closePicker() {
  if (picker) lv_obj_del(picker);  // lijst alleen in het geheugen zolang hij open is
  picker = nullptr;
  pickerList = nullptr;
  pickerSortLbl = nullptr;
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
    lv_label_set_text_fmt(n, "%s\n#%06X alleen meting#", name, (unsigned)(selected ? TEXT : DIM));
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
  lv_obj_t *selRow = pickerRow(pickerList, "Automatisch", "dichtstbij", selectedCode[0] == 0, PICK_AUTO);
  char right[24], km[16];
  if (pickerPinned >= 0) {
    fmtKm(pickerDist[pickerPinned], km, sizeof(km));
    snprintf(right, sizeof(right), "%s km", km);
    selRow = pickerRow(pickerList, STATIONS[pickerPinned].naam, right, true, pickerPinned,
                       !STATIONS[pickerPinned].full());
  }
  lv_obj_t *first = nullptr;
  if (pickerPage > 0) first = pageButton("Vorige meetpunten", PICK_PREV);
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
  if (to < pickerCount) pageButton("Meer meetpunten", PICK_MORE);
  lv_obj_update_layout(pickerList);
  if (pickerPage > 0) lv_obj_scroll_to_view(first, LV_ANIM_OFF);
  else if (pickerByName && selectedCode[0] == 0) lv_obj_scroll_to_y(pickerList, 0, LV_ANIM_OFF);
  else lv_obj_scroll_to_view(selRow, LV_ANIM_OFF);
  if (pickerSortLbl) lv_label_set_text(pickerSortLbl, pickerByName ? "Op afstand" : "Op naam");
}

// "'s-Gravenhage" sorteert onder de G.
const char *sortName(const char *n) { return strncmp(n, "'s-", 3) == 0 ? n + 3 : n; }

bool pickerBefore(int a, int b) {
  if (pickerByName) return strcasecmp(sortName(STATIONS[a].naam), sortName(STATIONS[b].naam)) < 0;
  return pickerDist[a] < pickerDist[b];
}

// Lijst sorteren en filteren en de eerste pagina tonen. Zonder "Alle meetpunten"
// alleen meetpunten met verwachting of getij (het gekozen meetpunt altijd).
void fillPicker() {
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
  // Staat het gekozen meetpunt niet op de eerste pagina, dan komt het bovenaan.
  pickerPinned = -1;
  for (int k = PICKER_PAGE; k < pickerCount; ++k)
    if (strcmp(STATIONS[pickerOrder[k]].code, selectedCode) == 0) pickerPinned = pickerOrder[k];
  pickerPage = 0;
  fillPickerPage(nullptr);
}

// De sorteerknop zit niet in de lijst, dus direct opnieuw opbouwen kan.
void onPickerSort(lv_event_t *) {
  pickerByName = !pickerByName;
  fillPicker();
}

void onOpenPicker(lv_event_t *) {
  if (!pickerEnabled || picker) return;
  picker = lv_obj_create(lv_obj_get_parent(settings));
  lv_obj_remove_style_all(picker);
  lv_obj_set_size(picker, SCR_W, SCR_H);
  lv_obj_set_style_bg_color(picker, c(BG), 0);
  lv_obj_set_style_bg_opa(picker, LV_OPA_COVER, 0);
  lv_obj_clear_flag(picker, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_add_flag(picker, LV_OBJ_FLAG_CLICKABLE);  // tikken gaan niet door naar de instellingen
  // Klein scherm: titel rechts naast de sorteerknop
  if (small) lv_obj_align(label(picker, &font_sb18, TEXT, "Meetpunt"), LV_ALIGN_TOP_RIGHT, -16, 14);
  else lv_obj_align(label(picker, &font_b22, TEXT, "Meetpunt"), LV_ALIGN_TOP_MID, 0, wide ? 16 : 40);

  // Bovenaan: sorteren op afstand of op naam
  const int rowW = pickerRowW(), x0 = (SCR_W - rowW) / 2, yCtl = wide ? 56 : small ? 6 : 76;
  lv_obj_t *sort = lv_btn_create(picker);
  styleRoundButton(sort, wide ? 170 : small ? 112 : 132, 38, BTN);
  lv_obj_set_style_radius(sort, 19, 0);
  lv_obj_set_pos(sort, x0, yCtl);
  pickerSortLbl = label(sort, fUnit, TEXT);
  lv_obj_center(pickerSortLbl);
  lv_obj_add_event_cb(sort, onPickerSort, LV_EVENT_CLICKED, nullptr);

  lv_obj_t *list = box(picker);
  const int yList = yCtl + (small ? 44 : 48), yBack = wide ? 412 : small ? 196 : 396;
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

  lv_obj_t *back = lv_btn_create(picker);
  const int backW = small ? 140 : 180, backH = small ? 40 : 52;
  styleRoundButton(back, backW, backH, BTN);
  lv_obj_set_style_radius(back, backH / 2, 0);
  lv_obj_set_pos(back, (SCR_W - backW) / 2, yBack);
  lv_obj_center(label(back, fUnit, TEXT, "Terug"));
  lv_obj_add_event_cb(back, onPickerBack, LV_EVENT_CLICKED, nullptr);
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

  lv_obj_align(label(settings, small ? &font_sb18 : &font_b22, TEXT, "Instellingen"), LV_ALIGN_TOP_MID, 0,
               Y(52, 20, 8));

  valBack = stepRow(settings, 0, Y(96, 76, 40), "Terug", &btnMinus[0], &btnPlus[0], onStep, 0, 1);
  valAhead = stepRow(settings, 0, Y(158, 142, 88), "Vooruit", &btnMinus[1], &btnPlus[1], onStep, 2, 3);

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
  lv_label_set_long_mode(pillSub, LV_LABEL_LONG_SCROLL_CIRCULAR);
  lv_obj_set_width(pillSub, small ? 260 : 290);
  lv_obj_set_style_text_align(pillSub, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_align(pillSub, LV_ALIGN_TOP_MID, 0, Y(30, 36));
  strlcpy(stationNameBuf, stationName, sizeof(stationNameBuf));
  stationFixed = fixedStation;
  renderPill();

  placeMid(label(settings, small ? &font_sb15 : fLegend, STN, "Helderheid"), 1, Y(298, 74, 196));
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

  // Nachtmodus: scherm uit 's nachts, aan bij een tik
  lv_obj_t *nk = label(settings, fUnit, STN, "Nachtmodus");
  place(nk, 1, 92, Y(362, 150, 244));
  lblNightSub = label(settings, fSmall, DIM, "23:00 tot 7:00 rood en gedimd");
  place(lblNightSub, 1, 92, Y(384, 182, 278));
  swNight = lv_switch_create(settings);
  lv_obj_set_size(swNight, small ? 56 : 64, small ? 30 : 34);
  if (small) lv_obj_set_pos(swNight, SCR_W - 16 - 56, 244);
  else place(swNight, 1, 324, Y(366, 150));
  lv_obj_set_style_bg_color(swNight, c(BTN), LV_PART_MAIN);
  lv_obj_set_style_bg_color(swNight, c(MEAS), (lv_style_selector_t)LV_PART_INDICATOR | LV_STATE_CHECKED);
  lv_obj_add_event_cb(swNight, onNightToggle, LV_EVENT_VALUE_CHANGED, nullptr);

  // Alle meetpunten: ook die met alleen een meting (meren, kanalen). Breed: onder het meetpunt.
  lv_obj_t *ak = label(settings, fUnit, STN, "Alle meetpunten");
  place(ak, wide ? 0 : 1, 92, Y(420, 300, 304));
  place(label(settings, fSmall, DIM, "ook met alleen een meting"), wide ? 0 : 1, 92, Y(442, 332, 326));
  swAll = lv_switch_create(settings);
  lv_obj_set_size(swAll, small ? 56 : 64, small ? 30 : 34);
  if (small) lv_obj_set_pos(swAll, SCR_W - 16 - 56, 306);
  else place(swAll, wide ? 0 : 1, 324, Y(424, 302));
  lv_obj_set_style_bg_color(swAll, c(BTN), LV_PART_MAIN);
  lv_obj_set_style_bg_color(swAll, c(MEAS), (lv_style_selector_t)LV_PART_INDICATOR | LV_STATE_CHECKED);
  lv_obj_add_event_cb(swAll, onAllToggle, LV_EVENT_VALUE_CHANGED, nullptr);

  // Waarschuwing: lijn en melding alleen als het water dit niveau haalt
  valWarn = stepRow(settings, 1, Y(478, 222, 352), "Alarm", &btnWarn[0], &btnWarn[1], onWarnStep, 0, 1);
  lv_obj_set_style_text_font(valWarn, &font_b22, 0);
  lblWarnSub = label(settings, fSmall, DIM);
  if (wide || small) {  // smalle kolom: op twee regels
    lv_label_set_long_mode(lblWarnSub, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(lblWarnSub, small ? SCR_W - 20 : 340);
    lv_obj_set_style_text_align(lblWarnSub, LV_TEXT_ALIGN_CENTER, 0);
  }
  placeMid(lblWarnSub, 1, Y(536, 284, 398));
  renderWarnSetting();

  lv_obj_t *done = lv_btn_create(settings);
  styleRoundButton(done, small ? 150 : 180, small ? 46 : 56, DONE);
  lv_obj_set_style_radius(done, small ? 23 : 28, 0);
  lv_obj_center(label(done, fUnit, TEXT, "Klaar"));
  lv_obj_add_event_cb(done, onDone, LV_EVENT_CLICKED, nullptr);

  if (wide) {
    lv_obj_align(done, LV_ALIGN_BOTTOM_MID, 0, -22);
    lv_obj_clear_flag(settings, LV_OBJ_FLAG_SCROLLABLE);  // alles past
  } else if (small) {
    lv_obj_set_pos(done, (SCR_W - 150) / 2, 446);
    lv_obj_t *pad = box(settings);  // een beetje ruimte onder Klaar
    lv_obj_set_size(pad, 1, 16);
    lv_obj_set_pos(pad, 0, 446 + 46);
  } else {
    lv_obj_set_pos(done, 150, 572);
    lv_obj_t *pad = box(settings);  // ruimte onder Klaar zodat hij midden in beeld kan
    lv_obj_set_size(pad, 1, 150);
    lv_obj_set_pos(pad, 0, 628);
  }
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

void begin(const char *stationName, double distKm, bool fixedStation, int back, int ahead, int bright,
           const Callbacks &callbacks) {
  hoursBack = back;
  hoursAhead = ahead;
  brightness = bright;
  stationKm = distKm;
  cb = callbacks;
  shown.reset(time(nullptr));  // leeg raster: geen lijnen tot er gegevens zijn
  setLayout();

  lv_obj_t *scr = lv_scr_act();
  lv_obj_set_style_bg_color(scr, c(BG), 0);
  lv_obj_set_style_bg_opa(scr, LV_OPA_COVER, 0);
  lv_obj_clear_flag(scr, LV_OBJ_FLAG_SCROLLABLE);

  // Meetpunt en status
  lblStation = label(scr, fStation, STN, stationName);
  lv_label_set_long_mode(lblStation, LV_LABEL_LONG_SCROLL_CIRCULAR);
  lblStat = label(scr, fSmall, DIM);
  if (small) {
    lv_obj_set_width(lblStation, SCR_W - 98);
    lv_obj_set_pos(lblStation, 10, 5);
    lv_label_set_long_mode(lblStat, LV_LABEL_LONG_SCROLL_CIRCULAR);
    lv_obj_set_width(lblStat, SCR_W - 20);
    lv_obj_set_pos(lblStat, 10, 25);
  } else if (wide) {
    lv_obj_set_width(lblStation, 440);
    lv_obj_set_pos(lblStation, 24, 12);
    lv_obj_set_width(lblStat, 440);
    lv_obj_set_pos(lblStat, 24, 46);
  } else {
    lv_obj_set_width(lblStation, 290);
    lv_obj_set_style_text_align(lblStation, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_align(lblStation, LV_ALIGN_TOP_MID, 0, 38);
    lv_obj_set_width(lblStat, 320);
    lv_obj_set_style_text_align(lblStat, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_align(lblStat, LV_ALIGN_TOP_MID, 0, 63);
  }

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
  label(unitCol, small ? fSmall : fUnit, STN, "cm NAP");
  lblTrend = label(unitCol, small ? fSmall : fUnit, UP);

  // Maan links van het getal
  moonCanvas = lv_canvas_create(scr);
  lv_canvas_set_buffer(moonCanvas, moonBuf, moonSize, moonSize, LV_IMG_CF_TRUE_COLOR);
  if (small) lv_obj_set_pos(moonCanvas, SCR_W - 80, 4);
  else if (wide) lv_obj_set_pos(moonCanvas, SCR_W - 260, 12);
  else lv_obj_set_pos(moonCanvas, 52, 104);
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
  else if (wide) lv_obj_align(legend, LV_ALIGN_TOP_RIGHT, -24, 150);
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
  lv_obj_add_event_cb(chart, onOpenSettings, LV_EVENT_LONG_PRESSED, nullptr);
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

  warnLine = lv_line_create(scr);
  lv_obj_set_style_line_color(warnLine, c(ERR), 0);
  lv_obj_set_style_line_width(warnLine, 2, 0);
  lv_obj_set_style_line_dash_width(warnLine, 6, 0);
  lv_obj_set_style_line_dash_gap(warnLine, 4, 0);
  lv_obj_clear_flag(warnLine, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_add_flag(warnLine, LV_OBJ_FLAG_HIDDEN);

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

  for (int i = 0; i < MAX_HOUR_LABELS; ++i) {
    hourLbl[i] = label(scr, fSmall, DIM);
    hourTick[i] = box(scr);
    lv_obj_set_size(hourTick[i], 1, 5);
    lv_obj_set_style_bg_color(hourTick[i], c(ZERO), 0);
    lv_obj_set_style_bg_opa(hourTick[i], LV_OPA_COVER, 0);
  }

  // Hoog- en laagwater
  lblExt = label(scr, fExt, LEG);
  lv_label_set_recolor(lblExt, true);
  if (small) lv_obj_set_style_text_align(lblExt, LV_TEXT_ALIGN_RIGHT, 0);
  lblAgger = label(scr, fSmall, DIM);

  // Tandwiel
  lv_obj_t *gear = lv_btn_create(scr);
  lv_obj_set_size(gear, wide ? 60 : 48, wide ? 52 : small ? 30 : 40);
  if (small) lv_obj_set_pos(gear, SCR_W - 52, 0);
  else if (wide) lv_obj_set_pos(gear, SCR_W - 72, 8);
  else lv_obj_set_pos(gear, 216, 432);
  lv_obj_set_style_bg_opa(gear, LV_OPA_TRANSP, 0);
  lv_obj_set_style_shadow_width(gear, 0, 0);
  lv_obj_center(label(gear, fGear, GEAR, LV_SYMBOL_SETTINGS));
  lv_obj_add_event_cb(gear, onOpenSettings, LV_EVENT_CLICKED, nullptr);

  buildSettings(scr, stationName, fixedStation);
  renderValue();
  renderChart();
  renderTides();
  renderMoon(time(nullptr));
  renderStat();
}

void setNightMode(bool on, int startHour, int endHour) {
  nightMode = on;
  lv_label_set_text_fmt(lblNightSub, "%d:00 tot %d:00 rood en gedimd", startHour, endHour);
  if (on) lv_obj_add_state(swNight, LV_STATE_CHECKED);
  else lv_obj_clear_state(swNight, LV_STATE_CHECKED);
}

void setAllStations(bool on) {
  allStations = on;
  if (on) lv_obj_add_state(swAll, LV_STATE_CHECKED);
  else lv_obj_clear_state(swAll, LV_STATE_CHECKED);
}

void setRwsLevels(const int16_t levels[4]) {
  for (int k = 0; k < 4; ++k) rwsLevels[k] = levels ? levels[k] : 0;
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
  renderWarnSetting();
  refreshWarning();
}

void setHome(double lat, double lon, const char *code) {
  homeLat = lat;
  homeLon = lon;
  strlcpy(selectedCode, code ? code : "", sizeof(selectedCode));
  pickerEnabled = true;
  renderPill();
}

void setStation(const char *name, double distKm, bool fixedStation) {
  strlcpy(stationNameBuf, name, sizeof(stationNameBuf));
  stationKm = distKm;
  stationFixed = fixedStation;
  lv_label_set_text(lblStation, name);
  renderPill();
  shown.reset(clockNow ? clockNow : time(nullptr));
  strlcpy(statusText, "Gegevens ophalen...", sizeof(statusText));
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

void tick(time_t now) {
  clockNow = now;
  if (toastUntil && lv_tick_get() >= toastUntil) toastUntil = 0;
  renderStat();
  renderMoon(now);
}

}  // namespace ui
