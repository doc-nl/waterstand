// Datamodel en hulpfuncties zonder hardware-afhankelijkheden (ook op een pc te testen).
#pragma once

#include <stdint.h>
#include <time.h>

#include "stations.h"

namespace waterdata {

constexpr int SLOT_SECONDS = 600;  // Rijkswaterstaat levert 10-minutenwaarden
constexpr int SLOTS_PER_HOUR = 3600 / SLOT_SECONDS;
constexpr int MAX_HOURS = 48;                          // zo ver terug en vooruit is er data
constexpr int FETCH_HOURS_AHEAD = 48;                  // verwachting en astronomisch getij vooruit
constexpr int NOW_SLOT = MAX_HOURS * SLOTS_PER_HOUR;  // index van "nu" in het raster
constexpr int GRID_SLOTS = NOW_SLOT + FETCH_HOURS_AHEAD * SLOTS_PER_HOUR + 1;  // 48 uur terug t/m 48 uur vooruit
constexpr int16_t NO_VALUE = INT16_MAX;                // gelijk aan LV_CHART_POINT_NONE

enum Series { METING = 0, VERWACHTING = 1, ASTRONOMISCH = 2, SERIES_COUNT = 3 };

// Waarden in cm t.o.v. NAP op een vast raster van 10 minuten rond "nu".
struct Data {
  time_t gridStart = 0;  // tijdstip (UTC epoch) van slot 0
  time_t fetchedAt = 0;  // moment van ophalen ("nu" voor deze gegevens)
  int16_t values[SERIES_COUNT][GRID_SLOTS];
  time_t lastMeasurementTime = 0;
  int16_t lastMeasurement = NO_VALUE;
  bool valid = false;
  const Station *astroFrom = nullptr;  // astronomisch getij van een ander meetpunt, of nullptr
  time_t fullFetchAt = 0;              // laatste keer dat alles is opgehaald (0 = nooit)
  char code[48] = "";                  // meetpunt van deze gegevens

  void reset(time_t now);
  // Laatste tijdstip in het raster (48 uur na nu).
  time_t gridEnd() const { return gridStart + (time_t)(GRID_SLOTS - 1) * SLOT_SECONDS; }
  // Zet het raster opnieuw rond `now` en schuift de bekende waarden mee (voor verversen
  // zonder alles opnieuw op te halen). Waarden die buiten het raster vallen vervallen.
  void rebase(time_t now);
  // Vult reeksen die hier helemaal ontbreken aan uit `prev` (zelfde raster): een leeg antwoord
  // bij een storing wist zo de grafiek niet. Geeft terug of er iets is aangevuld.
  bool fillFrom(const Data &prev);
  // Zet een waarde op het juiste slot. Geeft false als het tijdstip buiten het raster valt.
  bool put(Series s, time_t t, double value);
  // Bevat de reeks minstens een waarde?
  bool hasSeries(Series s) const;
};

// "2026-12-02T12:40:00.000+01:00" -> UTC epoch. Geeft false bij een ongeldig formaat.
bool parseIsoTime(const char *text, time_t &out);

// UTC epoch -> "2026-12-02T11:40:00.000+00:00" (formaat dat de API accepteert).
void formatIsoTime(time_t t, char *buf, int len);

// Afstand hemelsbreed in km van een locatie (decimale graden) tot een meetpunt.
double distanceKm(double lat, double lon, const Station &st);

// Dichtstbijzijnde meetpunt bij een locatie (decimale graden) voor de automatische
// keuze: een meetpunt met verwachting of astronomisch getij. Met includeBare mag ook
// een kaal meetpunt (alleen meting) winnen, als dat minstens 5 km dichterbij ligt.
const Station *nearestStation(double lat, double lon, double *distanceKm = nullptr, bool includeBare = false);

// Dichtstbijzijnde ander meetpunt met `flag` (StationFlags) binnen maxKm, of nullptr.
const Station *nearestWith(const Station &from, uint8_t flag, double maxKm);

// Meetpunt op code, of nullptr.
const Station *findStation(const char *code);

// Eenheid van de waterstand bij een meetpunt: "cm NAP", "cm MSL" (op zee), "cm pegel"
// (Duitsland, stand op de peilschaal) of "cm TAW" (België).
const char *unitFor(const char *code);
// Hoedanigheid voor het verzoek aan Rijkswaterstaat: "NAP" of "MSL".
const char *hoedanigheid(const char *code);

// Een hoog- of laagwater.
struct Tide {
  bool valid = false;
  time_t time = 0;
  int16_t value = 0;
};

// Eerstvolgend hoog- en laagwater na `now`, berekend uit de verwachting (of
// het astronomisch getij als er geen verwachting is).
// Bij een agger (dubbel laagwater) is `agger` true en bevat `lw2` het andere
// laagwater van het paar; `lw` is dan het eerstvolgende van de twee.
struct TideInfo {
  bool expected = false;  // uit de verwachting; false = uit het astronomisch getij
  Tide hw;
  Tide lw;
  bool agger = false;
  Tide lw2;
};
TideInfo nextTides(const Data &d, time_t now);
// Hoog- en laagwater om te tonen: alleen bij een meetpunt met astronomisch getij.
// Een rivier zonder getij (Venlo, Lobith) zou anders rimpels van een paar cm als HW/LW tonen.
TideInfo shownTides(const Data &d, time_t now);

// Maanfase: 0 = nieuwe maan, 0,25 = eerste kwartier, 0,5 = volle maan, 0,75 = laatste kwartier.
double moonPhase(time_t t);
// Verlicht deel van de maan, 0 t/m 1.
double moonIllumination(double phase);

// Springtij (+1), doodtij (-1) of daartussen (0). Springtij valt aan onze kust
// ongeveer twee tot drie dagen na volle en nieuwe maan, doodtij evenveel na het
// eerste en laatste kwartier.
int springNeap(time_t t);

// Eerste moment vanaf de laatste meting waarop de meting of de verwachting op
// of boven `level` (cm NAP) komt, met de hoogste waarde in die periode.
struct Exceedance {
  bool active = false;  // nu al (laatste meting) boven het niveau
  bool expected = false;
  time_t time = 0;      // eerste moment op of boven het niveau
  int16_t peak = 0;     // hoogste waarde op of boven het niveau
};
Exceedance checkLevel(const Data &d, int level);
// Hetzelfde voor onder `level` komen (ondergrens); peak is dan de laagste waarde.
Exceedance checkBelow(const Data &d, int level);

// Trend van de meting: +1 stijgend, -1 dalend, 0 gelijk/onbekend.
int trend(const Data &d);

// Hoeveel cm NAP boven ALAT ligt (het vlak van de zeekaart) bij een meetpunt, of 0 als ALAT daar
// niet zinvol is (rivieren, meren, op zee t.o.v. MSL) of niet bekend.
int napAboveAlat(const char *code);

// Wind bij het meetpunt (Open-Meteo), op 10 m hoogte.
struct WindHour {
  time_t time = 0;
  float speed = 0;  // m/s, gemiddeld
  float gust = 0;   // m/s, stoten
  float from = 0;   // graden, waar de wind vandaan komt
};
constexpr int WIND_AHEAD = 4;  // om de drie uur, twaalf uur vooruit
struct Wind {
  bool valid = false;
  WindHour now;
  WindHour ahead[WIND_AHEAD];
  int aheadCount = 0;
  WindHour maxGust;  // zwaarste stoot in de komende twaalf uur (time = 0: onbekend)
};

// Wat er opgehaald en getoond wordt onder hoog- en laagwater (instellingen).
enum ExtraParts : uint8_t { EXTRA_TEMP = 1, EXTRA_FLOW = 2, EXTRA_WIND = 4, EXTRA_ALL = 7 };

// Wind, watertemperatuur en rivierafvoer (alleen Nederland), als extra regel bij de waterstand.
constexpr int RIVERS = 2;  // Rijn bij Lobith, Maas bij Megen
struct Extra {
  bool valid = false;        // opgehaald (ook als er niets bruikbaars bij zat)
  time_t fetchedAt = 0;
  char forCode[48] = "";     // meetpunt waarvoor de temperatuur is gezocht
  bool hasTemp = false;
  float temp = 0;            // graden Celsius
  time_t tempTime = 0;
  const char *tempName = nullptr;  // meetpunt van de temperatuur
  float tempKm = 0;          // afstand van dat meetpunt tot het getoonde meetpunt
  bool hasFlow[RIVERS] = {false, false};
  float flow[RIVERS] = {0, 0};      // m³/s, laatste meting
  float flow24[RIVERS] = {-1, -1};  // verwachting over 24 uur, of -1
  Wind wind;
};

}  // namespace waterdata
