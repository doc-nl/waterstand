#include "ui_kalender.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

#include "fonts/fonts.h"
#include "taal.h"
#include "ui_delen.h"

namespace ui {

using namespace delen;
using getij::DAYS;
using getij::MARGIN;
using getij::Period;

namespace {

lv_obj_t *screen = nullptr, *list = nullptr, *subtitle = nullptr;
char station[64] = "", stationCode[48] = "";
int shownPage = 0;
time_t today = 0;  // middernacht
void (*request)(int page) = nullptr;
Period *firstPage = nullptr;  // bladzijde vanaf vandaag, in PSRAM

int listW() { return wide ? 660 : small ? 304 : 336; }

lv_obj_t *cell(lv_obj_t *row, int x, int w, lv_text_align_t align, const lv_font_t *font, uint32_t color, const char *text) {
  lv_obj_t *l = label(row, font, color, "");
  lv_label_set_recolor(l, true);
  lv_label_set_text(l, text);
  lv_obj_set_width(l, w);
  lv_obj_set_style_text_align(l, align, 0);
  lv_obj_set_pos(l, x, 0);
  return l;
}

// Kolommen: dag, LW, HW en op het brede scherm het getijverschil apart.
struct Columns {
  int day, dayW, lw, hw, w, range, rangeW;
};
Columns columns() {
  if (wide) return {14, 170, 184, 334, 140, 484, 162};
  if (small) return {8, 104, 112, 206, 90, 0, 0};
  return {10, 118, 126, 230, 96, 0, 0};
}

void addDay(const Period &p, int d) {
  const Columns k = columns();
  const bool isToday = p.dayStart[d] == today;
  lv_obj_t *row = box(list);
  lv_obj_set_size(row, listW(), LV_SIZE_CONTENT);
  lv_obj_set_style_pad_ver(row, small ? 5 : 7, 0);
  lv_obj_set_style_border_color(row, c(GRID), 0);
  lv_obj_set_style_border_width(row, 1, 0);
  lv_obj_set_style_border_side(row, LV_BORDER_SIDE_BOTTOM, 0);
  if (isToday) {
    lv_obj_set_style_bg_color(row, c(BTN), 0);
    lv_obj_set_style_bg_opa(row, LV_OPA_COVER, 0);
    lv_obj_set_style_radius(row, 10, 0);
  }

  struct tm tmv;
  const time_t noon = p.dayStart[d] + 12 * 3600;
  localtime_r(&noon, &tmv);
  char day[32], extra[96] = "";
  snprintf(day, sizeof(day), "%s %d %s", weekday(tmv.tm_wday), tmv.tm_mday, monthName(tmv.tm_mon));
  size_t n = 0;
  if (p.range[d] >= 0) n = snprintf(extra, sizeof(extra), "%d cm", (int)lroundf(p.range[d]));
  static const char *const QUARTERS[4] = {"nieuwe maan", "eerste kwartier", "volle maan", "laatste kwartier"};
  if (p.kind[d] != getij::NONE)
    n += snprintf(extra + n, sizeof(extra) - n, "%s#%06X %s#", n ? "\n" : "",
                  (unsigned)(p.kind[d] == getij::SPRING ? MEAS : WARN),
                  p.kind[d] == getij::SPRING ? L("springtij") : L("doodtij"));
  if (p.quarter[d] >= 0)
    snprintf(extra + n, sizeof(extra) - n, "%s%s", n ? "\n" : "", L(QUARTERS[p.quarter[d]]));

  char tides[2][128] = {"", ""};  // LW en HW
  size_t len[2] = {0, 0};
  for (int i = 0; i < p.count; ++i) {
    const getij::Extreme &e = p.extremes[i];
    if (e.time < p.dayStart[d] || e.time >= p.dayStart[d + 1]) continue;
    char t[8], v[12];
    fmtClock(e.time, t, sizeof(t));
    fmtSigned(v, sizeof(v), display(e.cm));
    char *buf = tides[e.high];
    size_t &m = len[e.high];
    if (m < sizeof(tides[0]) - 32) m += snprintf(buf + m, sizeof(tides[0]) - m, "%s%s  %s", m ? "\n" : "", t, v);
  }

  const lv_font_t *font = small ? &font_sb15 : fLegend;
  lv_obj_t *dl = cell(row, k.day, k.dayW, LV_TEXT_ALIGN_LEFT, font, isToday ? TEXT : STN, day);
  if (wide) {
    cell(row, k.range, k.rangeW, LV_TEXT_ALIGN_RIGHT, fSmall, STN, extra);
  } else {
    lv_obj_t *x = cell(row, k.day, k.dayW, LV_TEXT_ALIGN_LEFT, fSmall, DIM, extra);
    lv_obj_align_to(x, dl, LV_ALIGN_OUT_BOTTOM_LEFT, 0, 1);
  }
  cell(row, k.lw, k.w, LV_TEXT_ALIGN_RIGHT, font, LEG, tides[0]);
  cell(row, k.hw, k.w, LV_TEXT_ALIGN_RIGHT, font, TEXT, tides[1]);
}

void text(const char *t) {
  lv_obj_t *l = label(list, fSmall, LEG, t);
  lv_label_set_long_mode(l, LV_LABEL_LONG_WRAP);
  lv_obj_set_width(l, listW() - 24);
  lv_obj_set_style_text_align(l, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_style_pad_ver(l, 10, 0);
}

void go(int page);

void changePage(void *step) { go(shownPage + (int)(intptr_t)step); }
// De knop zit in de lijst die opnieuw wordt opgebouwd: dat kan pas na deze tik.
void onStep(lv_event_t *e) { lv_async_call(changePage, lv_event_get_user_data(e)); }

void stepButton(const char *t, int step) {
  lv_obj_t *gap = box(list);  // de knop los van de dagen
  lv_obj_set_size(gap, 1, 6);
  lv_obj_t *b = lv_btn_create(list);
  styleRoundButton(b, small ? 240 : 260, small ? 38 : 44, BTN);
  lv_obj_center(label(b, fLegend, TEXT, t));
  lv_obj_add_event_cb(b, onStep, LV_EVENT_CLICKED, (void *)(intptr_t)step);
}

void fill(const Period *p) {
  lv_obj_clean(list);
  if (shownPage > 0) stepButton(L("Vorige 4 weken"), -1);
  if (!p) {
    text(L("Getij ophalen..."));
  } else if (p->failed) {
    text(L("Ophalen mislukt. Sluit de kalender en probeer het zo nog eens."));
  } else if (!p->count) {
    text(shownPage ? L("Rijkswaterstaat heeft voor deze weken nog geen getij berekend.")
                   : L("Dit meetpunt heeft geen astronomisch getij."));
  } else {
    if (p->from) {
      char buf[128];
      snprintf(buf, sizeof(buf), L("Getij van %s"), p->from->naam);
      text(buf);
    }
    for (int d = MARGIN; d < MARGIN + DAYS; ++d) addDay(*p, d);
    if (shownPage < getij::MAX_PAGE) stepButton(L("Volgende 4 weken"), 1);
    text(wide ? L("Astronomisch getij van Rijkswaterstaat, zonder wind en afvoer.")
              : L("Astronomisch getij van Rijkswaterstaat, zonder wind en afvoer. Onder de dag staat het getijverschil."));
  }
  lv_obj_update_layout(list);
  lv_obj_scroll_to_y(list, 0, LV_ANIM_OFF);
}

void go(int page) {
  if (!screen || page < 0 || page > getij::MAX_PAGE) return;
  shownPage = page;
  if (page == 0) {
    fill(firstPage->valid || firstPage->failed ? firstPage : nullptr);
    return;
  }
  fill(nullptr);
  if (request) request(page);
}

void onClose(lv_event_t *) {
  if (screen) lv_obj_del_async(screen);
  screen = list = subtitle = nullptr;
}

}  // namespace

void setCalendarRequest(void (*fn)(int page)) { request = fn; }
bool calendarVisible() { return screen != nullptr; }

void openCalendar(const char *stationName, const Period &first) {
  if (screen) return;
  if (!firstPage) firstPage = (Period *)lv_mem_alloc(sizeof(Period));
  if (!firstPage) return;
  *firstPage = first;
  strlcpy(station, stationName, sizeof(station));
  strlcpy(stationCode, first.code, sizeof(stationCode));
  today = first.dayStart[MARGIN];
  shownPage = 0;

  screen = overlay();
  const int x0 = (SCR_W - listW()) / 2;
  int y;
  char sub[96];
  snprintf(sub, sizeof(sub), "%s · %s", station, unitShown());
  if (small) {
    lv_obj_set_pos(label(screen, &font_sb18, TEXT, L("Getijkalender")), x0 + 8, 6);
    subtitle = label(screen, fSmall, STN, sub);
    lv_obj_set_pos(subtitle, x0 + 8, 28);
    y = 48;
  } else {
    lv_obj_align(label(screen, &font_b22, TEXT, L("Getijkalender")), LV_ALIGN_TOP_MID, 0, wide ? 14 : 44);
    subtitle = label(screen, fSmall, STN, sub);
    lv_obj_align(subtitle, LV_ALIGN_TOP_MID, 0, wide ? 44 : 72);
    y = wide ? 72 : 92;
  }
  lv_label_set_long_mode(subtitle, LV_LABEL_LONG_DOT);
  lv_obj_set_size(subtitle, small ? 250 : listW() - 16, lv_font_get_line_height(fSmall));
  lv_obj_set_style_text_align(subtitle, small ? LV_TEXT_ALIGN_LEFT : LV_TEXT_ALIGN_CENTER, 0);

  // Kolomkoppen staan vast boven de lijst
  const Columns k = columns();
  lv_obj_t *head = box(screen);
  lv_obj_set_size(head, listW(), lv_font_get_line_height(fSmall));
  lv_obj_set_pos(head, x0, y);
  cell(head, k.lw, k.w, LV_TEXT_ALIGN_RIGHT, fSmall, DIM, L("LW"));
  cell(head, k.hw, k.w, LV_TEXT_ALIGN_RIGHT, fSmall, DIM, L("HW"));
  if (wide) cell(head, k.range, k.rangeW, LV_TEXT_ALIGN_RIGHT, fSmall, DIM, L("verschil"));
  y += lv_font_get_line_height(fSmall) + 3;

  list = box(screen);
  lv_obj_set_size(list, listW(), (wide ? SCR_H - 8 : small ? SCR_H - 2 : 424) - y);
  lv_obj_set_pos(list, x0, y);
  lv_obj_set_flex_flow(list, LV_FLEX_FLOW_COLUMN);
  lv_obj_set_flex_align(list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  lv_obj_add_flag(list, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_set_scroll_dir(list, LV_DIR_VER);
  lv_obj_set_scrollbar_mode(list, LV_SCROLLBAR_MODE_OFF);
  go(0);
  placeClose(screen, onClose);
}

void showCalendarPage(const Period &p) {
  if (!screen || strcmp(p.code, stationCode) != 0) return;
  if (p.page == 0) {
    *firstPage = p;
    today = p.dayStart[MARGIN];
  }
  if (p.page == shownPage) fill(&p);
}

void calendarIcon(lv_obj_t *parent, int size) {
  lv_obj_t *o = box(parent);
  lv_obj_set_size(o, size, size);
  lv_obj_center(o);
  lv_obj_set_style_radius(o, size / 6, 0);
  lv_obj_set_style_border_width(o, 2, 0);
  lv_obj_set_style_border_color(o, c(GEAR), 0);
  auto dot = [&](int x, int y, int w, int h) {
    lv_obj_t *d = box(o);
    lv_obj_set_size(d, w, h);
    lv_obj_set_pos(d, x, y);
    lv_obj_set_style_bg_color(d, c(GEAR), 0);
    lv_obj_set_style_bg_opa(d, LV_OPA_COVER, 0);
  };
  const int in = size - 4, s = size >= 24 ? 4 : 3;  // binnen de rand
  dot(0, 0, in, in / 4);
  for (int r = 0; r < 2; ++r)
    for (int k = 0; k < 3; ++k)
      dot((in - 3 * s) * (k + 1) / 4 + k * s, in / 4 + (in * 3 / 4 - 2 * s) * (r + 1) / 3 + r * s, s, s);
}

}  // namespace ui
