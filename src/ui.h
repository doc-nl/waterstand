// Gebruikersinterface (LVGL 8) voor het ronde 480x480 scherm en het brede
// 800x480 scherm (de opmaak volgt uit de afmetingen van het LVGL-scherm).
// Ontwerp: zie de mockup "Waterstand rond scherm" (fonts, kleuren en maten in ui.cpp).
#pragma once

#include <lvgl.h>
#include <stdint.h>

#include "getij.h"
#include "waterdata.h"

namespace ui {

constexpr int16_t NO_LEVEL = INT16_MIN;  // geen grens

struct Callbacks {
  void (*windowChanged)(int hoursBack, int hoursAhead) = nullptr;  // grafiekvenster gewijzigd
  void (*brightnessChanged)(int percent) = nullptr;                // helderheid gewijzigd
  void (*stationChanged)(const char *code) = nullptr;              // meetpunt gekozen ("" = automatisch)
  void (*nightModeChanged)(int mode) = nullptr;                    // nachtmodus (NIGHT_OFF/ON/AUTO)
  void (*allStationsChanged)(bool on) = nullptr;                   // ook meetpunten met alleen een meting
  void (*warnLevelChanged)(int mode) = nullptr;                    // waarschuwing (-1 = RWS, 0 = uit, cm NAP)
  void (*extraChanged)(int parts) = nullptr;                       // wind, temperatuur, afvoer (ExtraParts)
  void (*alatChanged)(bool on) = nullptr;                          // hoogte t.o.v. ALAT
  void (*languageChanged)(int language) = nullptr;                 // taal::NL of taal::EN
  void (*calendarPage)(int page) = nullptr;                        // bladzijde van de getijkalender nodig
};

// fixedStation: true als het meetpunt met STATION_CODE is vastgezet.
void begin(const char *stationName, double distanceKm, bool fixedStation, int hoursBack, int hoursAhead,
           int brightness, const Callbacks &callbacks);

// Maakt het meetpunt kiesbaar in de instellingen: een lijst gesorteerd op afstand
// tot (lat, lon). selectedCode is het gekozen meetpunt, of "" voor automatisch.
void setHome(double lat, double lon, const char *selectedCode);

// Beginwaarden van de instellingen (na begin aanroepen).
// Nachtmodus: uit, altijd aan, of automatisch van zonsondergang tot zonsopgang.
enum NightMode { NIGHT_OFF = 0, NIGHT_ON = 1, NIGHT_AUTO = 2 };
void setNightMode(int mode);
// Tijden onder Auto, bijvoorbeeld "16:31 tot 8:39" (zonsondergang vandaag, zonsopgang morgen).
void setNightInfo(const char *autoText);
void setAllStations(bool on);  // ook meetpunten met alleen een meting in de lijst
void setWarnLevel(int mode);  // -1 = grenzen van Rijkswaterstaat, 0 = uit, anders cm NAP
void setExtraParts(int parts);  // wat er onder hoog- en laagwater staat (waterdata::ExtraParts)
void setAlat(bool on);        // hoogtes t.o.v. ALAT bij meetpunten die dat hebben

// Wind, watertemperatuur en afvoer van Rijn en Maas (onder hoog- en laagwater).
// Een lege (niet geldige) Extra haalt de regel weg.
void showExtra(const waterdata::Extra &extra);

// Astronomisch getij vanaf vandaag bij het meetpunt: springtij en doodtij, en de eerste
// bladzijde van de getijkalender.
void showTide(const getij::Period &period);

// Grenswaarden van Rijkswaterstaat voor het huidige meetpunt: bovengrenzen (licht
// verhoogd, verhoogd, hoogwater, extreem) en een ondergrens (verlaagd), elk NO_LEVEL
// als die er niet is. upper = nullptr: geen grenzen.
void setRwsLevels(const int16_t upper[4], int16_t low = NO_LEVEL);

// Zet pixels om naar rood (nachtmodus); aanroepen in de flush van het scherm.
void nightColors(lv_color_t *px, uint32_t n);

// Maakt pixels donkerder (percent 0-100), voor schermen zonder dimbare verlichting.
void dimColors(lv_color_t *px, uint32_t n, int percent);

// Ander meetpunt tonen (na een keuze). Wist de getoonde gegevens tot er nieuwe zijn.
void setStation(const char *name, double distanceKm, bool fixedStation);

// Code van het getoonde meetpunt (ook bij automatisch), voor vegen naar het volgende.
void setStationCode(const char *code);

// Ruwe aanrakingen (0, 1 of 2 vingers), bij elke uitlezing van het touchscreen,
// voordat LVGL de eerste vinger verwerkt. Voor slepen, knijpen en vegen.
void touch(int count, const int16_t *xs, const int16_t *ys);

// Statusregel onder de naam van het meetpunt (verbinden, fouten).
enum class Status { Info, Warning, Error };
void showStatus(const char *text, Status kind = Status::Info);

// Standaardvenster van de grafiek (uren terug en vooruit, 1-24).
void setWindow(int hoursBack, int hoursAhead);

// Nieuwe gegevens tonen (de UI bewaart een eigen kopie).
void showData(const waterdata::Data &data);

// Elke minuut aanroepen: werkt de leeftijd van de gegevens bij.
void tick(time_t now);

}  // namespace ui
