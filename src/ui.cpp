#include "ui.h"

#include <lvgl.h>
#include <stdio.h>
#include <time.h>

namespace ui {

using namespace waterdata;

namespace {

// Kleuren van de drie lijnen
const lv_color_t COLOR_METING = lv_color_hex(0x4FC3F7);
const lv_color_t COLOR_VERWACHTING = lv_color_hex(0xFF9800);
const lv_color_t COLOR_ASTRONOMISCH = lv_color_hex(0xE040FB);
const lv_color_t COLOR_TEXT = lv_color_hex(0xFFFFFF);
const lv_color_t COLOR_DIM = lv_color_hex(0xA0A0A0);
const lv_color_t COLOR_ERROR = lv_color_hex(0xFF6E6E);

// Indeling, binnen de ronde rand van het scherm
constexpr int CHART_X = 92;
constexpr int CHART_Y = 168;
constexpr int CHART_W = 300;
constexpr int CHART_H = 168;

Data shown;  // kopie van de getoonde gegevens; de grafiek wijst hiernaar
int hoursBack = 6;
int hoursAhead = 6;
WindowChangedCb changeCb = nullptr;

lv_obj_t *lblStation, *lblValue, *lblUnit, *lblTrend, *lblSub;
lv_obj_t *chart, *nowLine, *lblNow, *lblStart, *lblEnd;
lv_chart_series_t *series[SERIES_COUNT];
lv_obj_t *btnWindow, *lblWindow;
lv_obj_t *settings, *lblBack, *lblAhead, *sliderBack, *sliderAhead;

lv_obj_t *makeLabel(lv_obj_t *parent, const lv_font_t *font, lv_color_t color) {
  lv_obj_t *l = lv_label_create(parent);
  lv_obj_set_style_text_font(l, font, 0);
  lv_obj_set_style_text_color(l, color, 0);
  lv_label_set_text(l, "");
  return l;
}

void updateWindowLabels() {
  lv_label_set_text_fmt(lblWindow, LV_SYMBOL_SETTINGS "  %d uur terug | %d uur vooruit", hoursBack, hoursAhead);
  lv_label_set_text_fmt(lblBack, "Terug: %d uur", hoursBack);
  lv_label_set_text_fmt(lblAhead, "Vooruit: %d uur", hoursAhead);
}

// Kies een nette stapgrootte voor de y-as.
void chooseRange(int lo, int hi, int &outLo, int &outHi, int &ticks) {
  static const int STEPS[] = {5, 10, 20, 25, 50, 100, 200, 500};
  int step = STEPS[0];
  for (int s : STEPS) {
    step = s;
    int a = (lo >= 0 ? lo / s : -((-lo + s - 1) / s)) * s;
    int b = (hi >= 0 ? (hi + s - 1) / s : -((-hi) / s)) * s;
    if ((b - a) / s <= 5) break;
  }
  outLo = (lo >= 0 ? lo / step : -((-lo + step - 1) / step)) * step;
  outHi = (hi >= 0 ? (hi + step - 1) / step : -((-hi) / step)) * step;
  if (outHi == outLo) outHi = outLo + step;
  ticks = (outHi - outLo) / step + 1;
}

void renderChart() {
  int first = NOW_SLOT - hoursBack * SLOTS_PER_HOUR;
  int count = (hoursBack + hoursAhead) * SLOTS_PER_HOUR + 1;

  // Verticale lijn op "nu" en de labels onder de grafiek
  int nowX = CHART_X + (CHART_W - 1) * (hoursBack * SLOTS_PER_HOUR) / (count - 1);
  lv_obj_set_pos(nowLine, nowX - 1, CHART_Y);
  lv_obj_align_to(lblNow, nowLine, LV_ALIGN_OUT_TOP_MID, 0, -2);
  lv_label_set_text_fmt(lblStart, "-%du", hoursBack);
  lv_label_set_text_fmt(lblEnd, "+%du", hoursAhead);
  lv_obj_align_to(lblStart, chart, LV_ALIGN_OUT_BOTTOM_LEFT, 0, 4);
  lv_obj_align_to(lblEnd, chart, LV_ALIGN_OUT_BOTTOM_RIGHT, 0, 4);

  if (!shown.valid) return;

  lv_chart_set_point_count(chart, count);
  int lo = INT16_MAX, hi = INT16_MIN;
  for (int s = 0; s < SERIES_COUNT; ++s) {
    lv_chart_set_ext_y_array(chart, series[s], (lv_coord_t *)&shown.values[s][first]);
    for (int i = 0; i < count; ++i) {
      int16_t v = shown.values[s][first + i];
      if (v == NO_VALUE) continue;
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }
  }
  if (lo > hi) {  // geen enkele waarde in beeld
    lo = -100;
    hi = 100;
  }
  int rLo, rHi, ticks;
  chooseRange(lo - 5, hi + 5, rLo, rHi, ticks);
  lv_chart_set_range(chart, LV_CHART_AXIS_PRIMARY_Y, rLo, rHi);
  lv_chart_set_axis_tick(chart, LV_CHART_AXIS_PRIMARY_Y, 6, 3, ticks, 1, true, 50);
  lv_chart_set_div_line_count(chart, ticks, 0);
  lv_chart_refresh(chart);
}

void renderValue() {
  if (shown.lastMeasurement == NO_VALUE) {
    lv_label_set_text(lblValue, "--");
    lv_label_set_text(lblTrend, "");
    lv_obj_set_style_text_color(lblSub, COLOR_DIM, 0);
    lv_label_set_text(lblSub, "geen actuele meting");
  } else {
    lv_label_set_text_fmt(lblValue, "%d", shown.lastMeasurement);
    int t = trend(shown);
    lv_label_set_text(lblTrend, t > 0 ? LV_SYMBOL_UP : t < 0 ? LV_SYMBOL_DOWN : LV_SYMBOL_MINUS);

    struct tm tmv;
    localtime_r(&shown.lastMeasurementTime, &tmv);
    char buf[48];
    snprintf(buf, sizeof(buf), "gemeten om %02d:%02d", tmv.tm_hour, tmv.tm_min);
    lv_obj_set_style_text_color(lblSub, COLOR_DIM, 0);
    lv_label_set_text(lblSub, buf);
  }
  lv_obj_align(lblValue, LV_ALIGN_TOP_MID, -18, 72);
  lv_obj_align_to(lblUnit, lblValue, LV_ALIGN_OUT_RIGHT_BOTTOM, 8, -8);
  lv_obj_align_to(lblTrend, lblValue, LV_ALIGN_OUT_RIGHT_TOP, 8, 6);
}

void onSlider(lv_event_t *) {
  hoursBack = lv_slider_get_value(sliderBack);
  hoursAhead = lv_slider_get_value(sliderAhead);
  updateWindowLabels();
  renderChart();
}

void onOpenSettings(lv_event_t *) { lv_obj_clear_flag(settings, LV_OBJ_FLAG_HIDDEN); }

void onCloseSettings(lv_event_t *) {
  lv_obj_add_flag(settings, LV_OBJ_FLAG_HIDDEN);
  if (changeCb) changeCb(hoursBack, hoursAhead);
}

lv_obj_t *makeSlider(lv_obj_t *parent, int value) {
  lv_obj_t *s = lv_slider_create(parent);
  lv_obj_set_width(s, 260);
  lv_slider_set_range(s, 1, MAX_HOURS);
  lv_slider_set_value(s, value, LV_ANIM_OFF);
  lv_obj_add_event_cb(s, onSlider, LV_EVENT_VALUE_CHANGED, nullptr);
  return s;
}

void buildSettings(lv_obj_t *scr) {
  settings = lv_obj_create(scr);
  lv_obj_remove_style_all(settings);
  lv_obj_set_size(settings, 480, 480);
  lv_obj_set_style_bg_color(settings, lv_color_black(), 0);
  lv_obj_set_style_bg_opa(settings, LV_OPA_90, 0);
  lv_obj_add_flag(settings, LV_OBJ_FLAG_HIDDEN);
  lv_obj_clear_flag(settings, LV_OBJ_FLAG_SCROLLABLE);

  lv_obj_t *title = makeLabel(settings, &lv_font_montserrat_28, COLOR_TEXT);
  lv_label_set_text(title, "Grafiek");
  lv_obj_align(title, LV_ALIGN_TOP_MID, 0, 80);

  lblBack = makeLabel(settings, &lv_font_montserrat_20, COLOR_TEXT);
  lv_obj_align(lblBack, LV_ALIGN_TOP_MID, 0, 150);
  sliderBack = makeSlider(settings, hoursBack);
  lv_obj_align(sliderBack, LV_ALIGN_TOP_MID, 0, 190);

  lblAhead = makeLabel(settings, &lv_font_montserrat_20, COLOR_TEXT);
  lv_obj_align(lblAhead, LV_ALIGN_TOP_MID, 0, 250);
  sliderAhead = makeSlider(settings, hoursAhead);
  lv_obj_align(sliderAhead, LV_ALIGN_TOP_MID, 0, 290);

  lv_obj_t *btn = lv_btn_create(settings);
  lv_obj_set_size(btn, 140, 50);
  lv_obj_align(btn, LV_ALIGN_TOP_MID, 0, 350);
  lv_obj_add_event_cb(btn, onCloseSettings, LV_EVENT_CLICKED, nullptr);
  lv_obj_t *l = makeLabel(btn, &lv_font_montserrat_20, COLOR_TEXT);
  lv_label_set_text(l, "Klaar");
  lv_obj_center(l);
}

}  // namespace

void begin(const char *stationName, int back, int ahead, WindowChangedCb onChange) {
  hoursBack = back;
  hoursAhead = ahead;
  changeCb = onChange;
  shown.valid = false;

  lv_obj_t *scr = lv_scr_act();
  lv_obj_set_style_bg_color(scr, lv_color_black(), 0);
  lv_obj_set_style_bg_opa(scr, LV_OPA_COVER, 0);
  lv_obj_clear_flag(scr, LV_OBJ_FLAG_SCROLLABLE);

  lblStation = makeLabel(scr, &lv_font_montserrat_20, COLOR_TEXT);
  lv_label_set_long_mode(lblStation, LV_LABEL_LONG_SCROLL_CIRCULAR);
  lv_obj_set_width(lblStation, 280);
  lv_obj_set_style_text_align(lblStation, LV_TEXT_ALIGN_CENTER, 0);
  lv_label_set_text(lblStation, stationName);
  lv_obj_align(lblStation, LV_ALIGN_TOP_MID, 0, 40);

  lblValue = makeLabel(scr, &lv_font_montserrat_48, COLOR_TEXT);
  lv_label_set_text(lblValue, "--");
  lblUnit = makeLabel(scr, &lv_font_montserrat_16, COLOR_DIM);
  lv_label_set_text(lblUnit, "cm NAP");
  lblTrend = makeLabel(scr, &lv_font_montserrat_20, COLOR_METING);

  lblSub = makeLabel(scr, &lv_font_montserrat_16, COLOR_DIM);
  lv_obj_set_width(lblSub, 320);
  lv_obj_set_style_text_align(lblSub, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_align(lblSub, LV_ALIGN_TOP_MID, 0, 128);

  // Grafiek
  chart = lv_chart_create(scr);
  lv_obj_set_pos(chart, CHART_X, CHART_Y);
  lv_obj_set_size(chart, CHART_W, CHART_H);
  lv_chart_set_type(chart, LV_CHART_TYPE_LINE);
  lv_obj_set_style_bg_opa(chart, LV_OPA_TRANSP, 0);
  lv_obj_set_style_border_width(chart, 0, 0);
  lv_obj_set_style_pad_all(chart, 0, 0);
  lv_obj_set_style_radius(chart, 0, 0);
  lv_obj_set_style_line_color(chart, lv_color_hex(0x303030), LV_PART_MAIN);
  lv_obj_set_style_text_color(chart, COLOR_DIM, LV_PART_TICKS);
  lv_obj_set_style_text_font(chart, &lv_font_montserrat_14, LV_PART_TICKS);
  lv_obj_set_style_line_color(chart, COLOR_DIM, LV_PART_TICKS);
  lv_obj_set_style_size(chart, 0, LV_PART_INDICATOR);  // geen bolletjes op de punten
  lv_obj_set_style_line_width(chart, 2, LV_PART_ITEMS);
  lv_obj_clear_flag(chart, LV_OBJ_FLAG_CLICKABLE);

  // Volgorde bepaalt wat bovenop ligt: astronomisch onder, meting boven.
  series[ASTRONOMISCH] = lv_chart_add_series(chart, COLOR_ASTRONOMISCH, LV_CHART_AXIS_PRIMARY_Y);
  series[VERWACHTING] = lv_chart_add_series(chart, COLOR_VERWACHTING, LV_CHART_AXIS_PRIMARY_Y);
  series[METING] = lv_chart_add_series(chart, COLOR_METING, LV_CHART_AXIS_PRIMARY_Y);

  nowLine = lv_obj_create(scr);
  lv_obj_remove_style_all(nowLine);
  lv_obj_set_size(nowLine, 2, CHART_H);
  lv_obj_set_style_bg_color(nowLine, COLOR_TEXT, 0);
  lv_obj_set_style_bg_opa(nowLine, LV_OPA_50, 0);
  lv_obj_set_pos(nowLine, CHART_X + CHART_W / 2, CHART_Y);

  lblNow = makeLabel(scr, &lv_font_montserrat_14, COLOR_DIM);
  lv_label_set_text(lblNow, "nu");
  lblStart = makeLabel(scr, &lv_font_montserrat_14, COLOR_DIM);
  lblEnd = makeLabel(scr, &lv_font_montserrat_14, COLOR_DIM);

  // Legenda
  lv_obj_t *legend = lv_obj_create(scr);
  lv_obj_remove_style_all(legend);
  lv_obj_set_size(legend, LV_SIZE_CONTENT, LV_SIZE_CONTENT);
  lv_obj_set_flex_flow(legend, LV_FLEX_FLOW_ROW);
  lv_obj_set_style_pad_column(legend, 14, 0);
  const char *names[SERIES_COUNT] = {"meting", "verwachting", "astronomisch"};
  const lv_color_t colors[SERIES_COUNT] = {COLOR_METING, COLOR_VERWACHTING, COLOR_ASTRONOMISCH};
  for (int s = 0; s < SERIES_COUNT; ++s) {
    lv_obj_t *l = makeLabel(legend, &lv_font_montserrat_14, colors[s]);
    lv_label_set_text(l, names[s]);
  }
  lv_obj_align(legend, LV_ALIGN_TOP_MID, 0, 366);

  // Knop voor het venster van de grafiek
  btnWindow = lv_btn_create(scr);
  lv_obj_set_size(btnWindow, LV_SIZE_CONTENT, 36);
  lv_obj_set_style_bg_color(btnWindow, lv_color_hex(0x202020), 0);
  lv_obj_set_style_pad_hor(btnWindow, 12, 0);
  lv_obj_add_event_cb(btnWindow, onOpenSettings, LV_EVENT_CLICKED, nullptr);
  lblWindow = makeLabel(btnWindow, &lv_font_montserrat_14, COLOR_TEXT);
  lv_obj_center(lblWindow);
  lv_obj_align(btnWindow, LV_ALIGN_TOP_MID, 0, 392);

  buildSettings(scr);
  updateWindowLabels();
  renderValue();
  renderChart();
}

void showStatus(const char *text, bool isError) {
  lv_obj_set_style_text_color(lblSub, isError ? COLOR_ERROR : COLOR_DIM, 0);
  lv_label_set_text(lblSub, text);
}

void setWindow(int back, int ahead) {
  hoursBack = back < 1 ? 1 : back > MAX_HOURS ? MAX_HOURS : back;
  hoursAhead = ahead < 1 ? 1 : ahead > MAX_HOURS ? MAX_HOURS : ahead;
  lv_slider_set_value(sliderBack, hoursBack, LV_ANIM_OFF);
  lv_slider_set_value(sliderAhead, hoursAhead, LV_ANIM_OFF);
  updateWindowLabels();
  renderChart();
}

void showData(const Data &data) {
  shown = data;
  renderValue();
  renderChart();
}

}  // namespace ui
