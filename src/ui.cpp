// Scherm volgens de mockup "Waterstand rond scherm":
//   meetpunt en status bovenaan, groot getal met trend, legenda met actuele
//   verwachting/astro/opzet, grafiek (x 82-408, y 214-370), eerstvolgend HW/LW
//   onderaan en een tandwiel voor de instellingen.
// Bediening: tik op de grafiek = volgend zoomniveau, lang drukken = zelf instellen.

#include "ui.h"

#include <lvgl.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <time.h>

#include "fonts/fonts.h"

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
constexpr int CH_L = 82, CH_R = 408, CH_T = 214, CH_B = 370;
constexpr int CH_W = CH_R - CH_L, CH_H = CH_B - CH_T;
constexpr int MAX_HOUR_LABELS = 14;
constexpr int MOON_SIZE = 30;

// Vaste zoomniveaus (uren terug, uren vooruit) voor een korte tik.
const int PRESETS[][2] = {{3, 3}, {6, 6}, {12, 12}};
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
lv_obj_t *moonCanvas, *lblMoon;
lv_color_t moonBuf[MOON_SIZE * MOON_SIZE];
lv_obj_t *pillTitle, *pillSub, *picker;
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
  lv_obj_align(bigRow, LV_ALIGN_TOP_MID, 0, 72);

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
  int aLast = valueAt(ASTRONOMISCH, last);
  if (last >= 0 && aLast != NO_VALUE) {
    fmtSigned(v, sizeof(v), shown.lastMeasurement - aLast);
    lv_label_set_text_fmt(lblOpzet, "opzet %s", v);
  } else {
    lv_label_set_text(lblOpzet, "");
  }
}

// ---- Grafiek -------------------------------------------------------------------------
int yFor(int value) { return CH_B - (int)lround((double)(value - rangeLo) * CH_H / (rangeHi - rangeLo)); }

void renderChart() {
  int first = NOW_SLOT - hoursBack * SLOTS_PER_HOUR;
  int count = (hoursBack + hoursAhead) * SLOTS_PER_HOUR + 1;
  nowIndex = hoursBack * SLOTS_PER_HOUR;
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
  int step = (hi - lo) > 250 ? 100 : 50;
  rangeLo = (int)floor((lo - 10) / (double)step) * step;
  rangeHi = (int)ceil((hi + 10) / (double)step) * step;
  int ticks = (rangeHi - rangeLo) / step + 1;

  lv_chart_set_point_count(chart, count);
  for (int s = 0; s < SERIES_COUNT; ++s)
    lv_chart_set_ext_y_array(chart, series[s], (lv_coord_t *)&shown.values[s][first]);
  lv_chart_set_range(chart, LV_CHART_AXIS_PRIMARY_Y, rangeLo, rangeHi);
  lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_Y, 8, 0, ticks, 1, true, 60);
  lv_chart_set_div_line_count(chart, ticks, 0);
  lv_chart_refresh(chart);

  // Toekomst iets lichter, stippellijn op "nu"
  int nowX = xFor(nowIndex);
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
  int hourStep = span <= 4 ? 1 : span <= 10 ? 2 : span <= 16 ? 3 : 4;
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
      lv_obj_set_pos(hourLbl[n], x - lv_obj_get_width(hourLbl[n]) / 2, CH_B + 7);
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
      // Astronomisch gestreept: om de 5 pixels een stuk overslaan
      ld->width = 2;
      ld->round_start = 0;
      ld->round_end = 0;
      if (dsc->p1 && ((dsc->p1->x - obj->coords.x1) / 5) % 2) ld->opa = LV_OPA_TRANSP;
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
  snprintf(sep, sizeof(sep), "  %s  ", DOT);
  lv_label_set_text_fmt(lblExt, "%s%s%s", hw, (hw[0] && lw[0]) ? sep : "", lw);

  if (ti.agger && ti.lw2.valid) {
    fmtClock(ti.lw2.time, t, sizeof(t));
    fmtSigned(v, sizeof(v), ti.lw2.value);
    if (ti.lw2.time > ti.lw.time)
      lv_label_set_text_fmt(lblAgger, "agger %s 2e laagwater %s %s", DOT, t, v);
    else
      lv_label_set_text_fmt(lblAgger, "agger %s 1e laagwater was %s %s", DOT, t, v);
    lv_obj_clear_flag(lblAgger, LV_OBJ_FLAG_HIDDEN);
    lv_obj_align(lblExt, LV_ALIGN_TOP_MID, 0, 394);
    lv_obj_align(lblAgger, LV_ALIGN_TOP_MID, 0, 415);
  } else {
    lv_obj_add_flag(lblAgger, LV_OBJ_FLAG_HIDDEN);
    lv_obj_align(lblExt, LV_ALIGN_TOP_MID, 0, 402);
  }
}

// ---- Maan ---------------------------------------------------------------------------------
void renderMoon(time_t now) {
  double phase = moonPhase(now);
  const lv_color_t lit = c(0xF2E8C9), dark = c(0x22313B), bg = c(BG);
  const float r = MOON_SIZE / 2.0f;
  const float k = cosf(2.0f * (float)M_PI * (float)phase);
  for (int y = 0; y < MOON_SIZE; ++y) {
    float dy = y + 0.5f - r;
    for (int x = 0; x < MOON_SIZE; ++x) {
      float dx = x + 0.5f - r;
      lv_color_t col = bg;
      if (dx * dx + dy * dy <= r * r) {
        float w = sqrtf(r * r - dy * dy);
        // Wassend: rechts verlicht; afnemend: links verlicht (noordelijk halfrond)
        bool isLit = phase < 0.5 ? dx >= w * k : dx <= -w * k;
        col = isLit ? lit : dark;
      }
      lv_canvas_set_px_color(moonCanvas, x, y, col);
    }
  }
  lv_label_set_text_fmt(lblMoon, "%d%%", (int)lround(moonIllumination(phase) * 100));
  lv_obj_align_to(lblMoon, moonCanvas, LV_ALIGN_OUT_BOTTOM_MID, 0, 2);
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
}

void onPickerBack(lv_event_t *) { closePicker(); }

void onPickStation(lv_event_t *e) {
  intptr_t idx = (intptr_t)lv_event_get_user_data(e);  // -1 = automatisch
  const char *code = idx < 0 ? "" : STATIONS[idx].code;
  closePicker();
  if (strcmp(code, selectedCode) == 0) return;
  strlcpy(selectedCode, code, sizeof(selectedCode));
  if (cb.stationChanged) cb.stationChanged(code);
}

lv_obj_t *pickerRow(lv_obj_t *list, const char *name, const char *right, bool selected, intptr_t idx) {
  lv_obj_t *row = lv_btn_create(list);
  styleRoundButton(row, 330, LV_SIZE_CONTENT, selected ? DONE : BTN);
  lv_obj_set_style_min_height(row, 46, 0);
  lv_obj_set_style_pad_ver(row, 7, 0);
  lv_obj_set_style_radius(row, 23, 0);
  lv_obj_add_event_cb(row, onPickStation, LV_EVENT_CLICKED, (void *)idx);
  lv_obj_t *n = label(row, &font_sb15, TEXT, name);
  lv_label_set_long_mode(n, LV_LABEL_LONG_WRAP);  // lange namen op twee regels
  lv_obj_set_width(n, 220);
  lv_obj_align(n, LV_ALIGN_LEFT_MID, 8, 0);
  lv_obj_t *r = label(row, &font_m14, selected ? TEXT : DIM, right);
  lv_obj_align(r, LV_ALIGN_RIGHT_MID, -8, 0);
  return row;
}

void onOpenPicker(lv_event_t *) {
  if (!pickerEnabled || picker) return;
  picker = lv_obj_create(settings);
  lv_obj_remove_style_all(picker);
  lv_obj_set_size(picker, 480, 480);
  lv_obj_set_style_bg_color(picker, c(BG), 0);
  lv_obj_set_style_bg_opa(picker, LV_OPA_COVER, 0);
  lv_obj_clear_flag(picker, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_add_flag(picker, LV_OBJ_FLAG_CLICKABLE);  // tikken gaan niet door naar de instellingen
  lv_obj_align(label(picker, &font_b22, TEXT, "Meetpunt"), LV_ALIGN_TOP_MID, 0, 44);

  lv_obj_t *list = box(picker);
  lv_obj_set_size(list, 346, 300);
  lv_obj_set_pos(list, 67, 84);
  lv_obj_set_flex_flow(list, LV_FLEX_FLOW_COLUMN);
  lv_obj_set_flex_align(list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_set_style_pad_row(list, 6, 0);
  lv_obj_add_flag(list, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_set_scroll_dir(list, LV_DIR_VER);
  lv_obj_set_scrollbar_mode(list, LV_SCROLLBAR_MODE_OFF);

  // Sorteer op afstand tot de ingestelde locatie
  static uint8_t order[AANTAL_STATIONS];
  static float dist[AANTAL_STATIONS];
  for (int i = 0; i < AANTAL_STATIONS; ++i) {
    order[i] = i;
    dist[i] = (float)distanceKm(homeLat, homeLon, STATIONS[i]);
  }
  for (int i = 1; i < AANTAL_STATIONS; ++i)  // invoegsorteren: 61 punten
    for (int j = i; j > 0 && dist[order[j]] < dist[order[j - 1]]; --j) {
      uint8_t t = order[j];
      order[j] = order[j - 1];
      order[j - 1] = t;
    }

  char right[24];
  lv_obj_t *selRow = pickerRow(list, "Automatisch", "dichtstbij", selectedCode[0] == 0, -1);
  for (int k = 0; k < AANTAL_STATIONS; ++k) {
    int i = order[k];
    char km[16];
    fmtKm(dist[i], km, sizeof(km));
    snprintf(right, sizeof(right), "%s km", km);
    bool sel = strcmp(STATIONS[i].code, selectedCode) == 0;
    lv_obj_t *row = pickerRow(list, STATIONS[i].naam, right, sel, i);
    if (sel) selRow = row;
  }
  lv_obj_update_layout(list);
  lv_obj_scroll_to_view(selRow, LV_ANIM_OFF);

  lv_obj_t *back = lv_btn_create(picker);
  styleRoundButton(back, 180, 52, BTN);
  lv_obj_set_style_radius(back, 26, 0);
  lv_obj_set_pos(back, 150, 396);
  lv_obj_center(label(back, &font_sb16, TEXT, "Terug"));
  lv_obj_add_event_cb(back, onPickerBack, LV_EVENT_CLICKED, nullptr);
}

void buildSettings(lv_obj_t *scr, const char *stationName, bool fixedStation) {
  settings = lv_obj_create(scr);
  lv_obj_remove_style_all(settings);
  lv_obj_set_size(settings, 480, 480);
  lv_obj_set_style_bg_color(settings, c(BG), 0);
  lv_obj_set_style_bg_opa(settings, LV_OPA_COVER, 0);
  lv_obj_clear_flag(settings, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_add_flag(settings, LV_OBJ_FLAG_HIDDEN);

  lv_obj_align(label(settings, &font_b22, TEXT, "Instellingen"), LV_ALIGN_TOP_MID, 0, 52);

  const char *names[2] = {"Terug", "Vooruit"};
  for (int i = 0; i < 2; ++i) {
    lv_obj_t *row = box(settings);
    lv_obj_set_pos(row, 80, i == 0 ? 96 : 162);
    lv_obj_set_size(row, 320, 52);
    lv_obj_set_flex_flow(row, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(row, LV_FLEX_ALIGN_SPACE_BETWEEN, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_t *k = label(row, &font_sb16, STN, names[i]);
    lv_obj_set_width(k, 84);
    btnMinus[i] = lv_btn_create(row);
    styleRoundButton(btnMinus[i], 52, 52, BTN);
    lv_obj_center(label(btnMinus[i], &font_b24, TEXT, MINUS));
    lv_obj_add_event_cb(btnMinus[i], onStep, LV_EVENT_CLICKED, (void *)(intptr_t)(i * 2));
    lv_obj_t *v = label(row, &font_b24, TEXT);
    lv_obj_set_width(v, 84);
    lv_obj_set_style_text_align(v, LV_TEXT_ALIGN_CENTER, 0);
    if (i == 0) valBack = v;
    else valAhead = v;
    btnPlus[i] = lv_btn_create(row);
    styleRoundButton(btnPlus[i], 52, 52, BTN);
    lv_obj_center(label(btnPlus[i], &font_b24, TEXT, "+"));
    lv_obj_add_event_cb(btnPlus[i], onStep, LV_EVENT_CLICKED, (void *)(intptr_t)(i * 2 + 1));
  }

  // Meetpunt: tik om te kiezen (als setHome is aangeroepen)
  lv_obj_t *pill = lv_btn_create(settings);
  styleRoundButton(pill, 340, 56, BTN);
  lv_obj_set_style_radius(pill, 28, 0);
  lv_obj_set_pos(pill, 70, 232);
  lv_obj_set_style_pad_all(pill, 0, 0);
  lv_obj_add_event_cb(pill, onOpenPicker, LV_EVENT_CLICKED, nullptr);
  pillTitle = label(pill, &font_sb16, TEXT);
  lv_obj_align(pillTitle, LV_ALIGN_TOP_MID, 0, 8);
  pillSub = label(pill, &font_m14, GEAR);
  lv_label_set_long_mode(pillSub, LV_LABEL_LONG_SCROLL_CIRCULAR);
  lv_obj_set_width(pillSub, 290);
  lv_obj_set_style_text_align(pillSub, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_align(pillSub, LV_ALIGN_TOP_MID, 0, 30);
  strlcpy(stationNameBuf, stationName, sizeof(stationNameBuf));
  stationFixed = fixedStation;
  renderPill();

  lv_obj_align(label(settings, &font_sb15, STN, "Helderheid"), LV_ALIGN_TOP_MID, 0, 304);
  slBright = lv_slider_create(settings);
  lv_obj_set_size(slBright, 260, 8);
  lv_obj_set_pos(slBright, 110, 340);
  lv_slider_set_range(slBright, 10, 100);
  lv_slider_set_value(slBright, brightness, LV_ANIM_OFF);
  lv_obj_set_style_bg_color(slBright, c(BTN), LV_PART_MAIN);
  lv_obj_set_style_bg_opa(slBright, LV_OPA_COVER, LV_PART_MAIN);
  lv_obj_set_style_bg_color(slBright, c(MEAS), LV_PART_INDICATOR);
  lv_obj_set_style_bg_color(slBright, c(MEAS), LV_PART_KNOB);
  lv_obj_add_event_cb(slBright, onBrightness, LV_EVENT_VALUE_CHANGED, nullptr);

  lv_obj_t *done = lv_btn_create(settings);
  styleRoundButton(done, 180, 56, DONE);
  lv_obj_set_style_radius(done, 28, 0);
  lv_obj_set_pos(done, 150, 388);
  lv_obj_center(label(done, &font_sb16, TEXT, "Klaar"));
  lv_obj_add_event_cb(done, onDone, LV_EVENT_CLICKED, nullptr);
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

  lv_obj_t *scr = lv_scr_act();
  lv_obj_set_style_bg_color(scr, c(BG), 0);
  lv_obj_set_style_bg_opa(scr, LV_OPA_COVER, 0);
  lv_obj_clear_flag(scr, LV_OBJ_FLAG_SCROLLABLE);

  // Meetpunt en status
  lblStation = label(scr, &font_sb18, STN, stationName);
  lv_label_set_long_mode(lblStation, LV_LABEL_LONG_SCROLL_CIRCULAR);
  lv_obj_set_width(lblStation, 290);
  lv_obj_set_style_text_align(lblStation, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_align(lblStation, LV_ALIGN_TOP_MID, 0, 38);
  lblStat = label(scr, &font_m14, DIM);
  lv_obj_set_width(lblStat, 320);
  lv_obj_set_style_text_align(lblStat, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_align(lblStat, LV_ALIGN_TOP_MID, 0, 63);

  // Groot getal met eenheid en trend
  bigRow = box(scr);
  lv_obj_set_size(bigRow, LV_SIZE_CONTENT, LV_SIZE_CONTENT);
  lv_obj_set_flex_flow(bigRow, LV_FLEX_FLOW_ROW);
  lv_obj_set_flex_align(bigRow, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_set_style_pad_column(bigRow, 12, 0);
  lblNum = label(bigRow, &font_xb86, TEXT, MINUS);
  lv_obj_set_style_text_letter_space(lblNum, -2, 0);
  lv_obj_t *unitCol = box(bigRow);
  lv_obj_set_size(unitCol, LV_SIZE_CONTENT, LV_SIZE_CONTENT);
  lv_obj_set_flex_flow(unitCol, LV_FLEX_FLOW_COLUMN);
  lv_obj_set_style_pad_row(unitCol, 2, 0);
  label(unitCol, &font_sb16, STN, "cm NAP");
  lblTrend = label(unitCol, &font_sb16, UP);

  // Maan links van het getal
  moonCanvas = lv_canvas_create(scr);
  lv_canvas_set_buffer(moonCanvas, moonBuf, MOON_SIZE, MOON_SIZE, LV_IMG_CF_TRUE_COLOR);
  lv_obj_set_pos(moonCanvas, 52, 104);
  lblMoon = label(scr, &font_m14, DIM);

  // Legenda met actuele waarden
  legend = box(scr);
  lv_obj_set_size(legend, LV_SIZE_CONTENT, LV_SIZE_CONTENT);
  lv_obj_set_flex_flow(legend, LV_FLEX_FLOW_ROW);
  lv_obj_set_flex_align(legend, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_set_style_pad_column(legend, 6, 0);
  swatch(legend, FCST, false);
  lblFcst = label(legend, &font_sb15, LEG);
  lv_obj_set_style_pad_right(lblFcst, 10, 0);
  swatch(legend, ASTRO, true);
  lblAstro = label(legend, &font_sb15, LEG);
  lv_obj_set_style_pad_right(lblAstro, 10, 0);
  lblOpzet = label(legend, &font_sb15, STN);
  lv_obj_align(legend, LV_ALIGN_TOP_MID, 0, 178);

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
  lv_obj_set_style_text_font(chart, &font_m14, LV_PART_TICKS);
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
    hourLbl[i] = label(scr, &font_m14, DIM);
    hourTick[i] = box(scr);
    lv_obj_set_size(hourTick[i], 1, 5);
    lv_obj_set_style_bg_color(hourTick[i], c(ZERO), 0);
    lv_obj_set_style_bg_opa(hourTick[i], LV_OPA_COVER, 0);
  }

  // Hoog- en laagwater
  lblExt = label(scr, &font_sb16, LEG);
  lv_label_set_recolor(lblExt, true);
  lblAgger = label(scr, &font_m14, DIM);

  // Tandwiel
  lv_obj_t *gear = lv_btn_create(scr);
  lv_obj_set_size(gear, 48, 40);
  lv_obj_set_pos(gear, 216, 432);
  lv_obj_set_style_bg_opa(gear, LV_OPA_TRANSP, 0);
  lv_obj_set_style_shadow_width(gear, 0, 0);
  lv_obj_center(label(gear, &lv_font_montserrat_20, GEAR, LV_SYMBOL_SETTINGS));
  lv_obj_add_event_cb(gear, onOpenSettings, LV_EVENT_CLICKED, nullptr);

  buildSettings(scr, stationName, fixedStation);
  renderValue();
  renderChart();
  renderTides();
  renderMoon(time(nullptr));
  renderStat();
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
