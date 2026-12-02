// Gebruikersinterface (LVGL 8) voor het ronde 480x480 scherm.
// Ontwerp: zie de mockup "Waterstand rond scherm" (fonts, kleuren en maten in ui.cpp).
#pragma once

#include <stdint.h>

#include "waterdata.h"

namespace ui {

struct Callbacks {
  void (*windowChanged)(int hoursBack, int hoursAhead) = nullptr;  // grafiekvenster gewijzigd
  void (*brightnessChanged)(int percent) = nullptr;                // helderheid gewijzigd
};

// fixedStation: true als het meetpunt met STATION_CODE is vastgezet.
void begin(const char *stationName, double distanceKm, bool fixedStation, int hoursBack, int hoursAhead,
           int brightness, const Callbacks &callbacks);

// Statusregel onder de naam van het meetpunt (verbinden, fouten).
enum class Status { Info, Warning, Error };
void showStatus(const char *text, Status kind = Status::Info);

// Venster van de grafiek aanpassen (uren terug en vooruit, 1-12).
void setWindow(int hoursBack, int hoursAhead);

// Nieuwe gegevens tonen (de UI bewaart een eigen kopie).
void showData(const waterdata::Data &data);

// Elke minuut aanroepen: werkt de leeftijd van de gegevens bij.
void tick(time_t now);

}  // namespace ui
