// Gebruikersinterface (LVGL 8) voor het ronde 480x480 scherm.
// Ontwerp: zie de mockup "Waterstand rond scherm" (fonts, kleuren en maten in ui.cpp).
#pragma once

#include <stdint.h>

#include "waterdata.h"

namespace ui {

struct Callbacks {
  void (*windowChanged)(int hoursBack, int hoursAhead) = nullptr;  // grafiekvenster gewijzigd
  void (*brightnessChanged)(int percent) = nullptr;                // helderheid gewijzigd
  void (*stationChanged)(const char *code) = nullptr;              // meetpunt gekozen ("" = automatisch)
  void (*nightModeChanged)(bool on) = nullptr;                     // nachtmodus aan/uit
  void (*warnLevelChanged)(int cm) = nullptr;                      // waarschuwingsniveau (0 = uit)
};

// fixedStation: true als het meetpunt met STATION_CODE is vastgezet.
void begin(const char *stationName, double distanceKm, bool fixedStation, int hoursBack, int hoursAhead,
           int brightness, const Callbacks &callbacks);

// Maakt het meetpunt kiesbaar in de instellingen: een lijst gesorteerd op afstand
// tot (lat, lon). selectedCode is het gekozen meetpunt, of "" voor automatisch.
void setHome(double lat, double lon, const char *selectedCode);

// Beginwaarden van de instellingen (na begin aanroepen).
void setNightMode(bool on, int startHour, int endHour);
void setWarnLevel(int cm);  // cm NAP, 0 = uit

// Ander meetpunt tonen (na een keuze). Wist de getoonde gegevens tot er nieuwe zijn.
void setStation(const char *name, double distanceKm, bool fixedStation);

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
