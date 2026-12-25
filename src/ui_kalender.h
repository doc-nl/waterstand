// Getijkalender op het scherm: per dag hoog- en laagwater, getijverschil, springtij en doodtij.
#pragma once

#include <lvgl.h>

#include "getij.h"

namespace ui {

// Opent de kalender bij het getoonde meetpunt, vanaf vandaag.
void openCalendar(const char *stationName, const getij::Period &first);
bool calendarVisible();
// Nieuwe bladzijde binnen; doet niets als de kalender dicht is of een andere bladzijde toont.
void showCalendarPage(const getij::Period &page);
// Vraagt een bladzijde aan (Callbacks::calendarPage).
void setCalendarRequest(void (*request)(int page));

// Klein blaadje van een kalender, getekend met vakjes (het lettertype heeft er geen).
void calendarIcon(lv_obj_t *parent, int size);

}  // namespace ui
