// Gebruikersinterface (LVGL 8) voor het ronde 480x480 scherm.
#pragma once

#include "waterdata.h"

namespace ui {

using WindowChangedCb = void (*)(int hoursBack, int hoursAhead);

void begin(const char *stationName, int hoursBack, int hoursAhead, WindowChangedCb onChange);

// Korte statusregel, bijvoorbeeld tijdens het verbinden of bij een fout.
void showStatus(const char *text, bool isError = false);

// Venster van de grafiek aanpassen (uren terug en vooruit, 1-12).
void setWindow(int hoursBack, int hoursAhead);

// Nieuwe gegevens tonen (de UI bewaart een eigen kopie).
void showData(const waterdata::Data &data);

}  // namespace ui
