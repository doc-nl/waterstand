// Getijkalender: hoog- en laagwater per dag uit het astronomisch getij van Rijkswaterstaat, met
// getijverschil, springtij en doodtij. Zelfde rekenwijze als GetijKalender in de apps.
// Zonder hardware, ook op een pc te testen.
#pragma once

#include <stdint.h>
#include <time.h>

#include "waterdata.h"

namespace getij {

constexpr int DAYS = 28;    // dagen per bladzijde
constexpr int MARGIN = 6;   // dagen extra aan beide kanten: springtij vergelijkt met de dagen eromheen
constexpr int TOTAL = DAYS + 2 * MARGIN;
constexpr int MAX_EXTREMES = 260;  // ongeveer 4 per dag, bij een agger iets meer
constexpr int MAX_PAGE = 26;       // twee jaar vooruit

struct Extreme {
  time_t time;
  int16_t cm;
  bool high;
};

enum Kind : int8_t { NEAP = -1, NONE = 0, SPRING = 1 };

struct Period {
  bool valid = false;   // opgehaald (count = 0: Rijkswaterstaat heeft hier geen getij)
  bool failed = false;  // ophalen mislukt
  char code[48] = "";   // meetpunt waarvoor gevraagd is
  const Station *from = nullptr;  // ander meetpunt waar het getij van komt, of nullptr
  int page = 0;         // 0 = vanaf vandaag, 1 = de vier weken erna, enzovoort
  time_t dayStart[TOTAL + 1] = {};  // lokale middernacht; dag MARGIN is de eerste getoonde
  int count = 0;
  Extreme extremes[MAX_EXTREMES];
  float range[TOTAL];     // getijverschil in cm, of -1 als onbekend
  Kind kind[TOTAL];       // springtij, doodtij of geen van beide
  int8_t quarter[TOTAL];  // maanfase op die dag: 0 nieuw, 1 eerste kwartier, 2 vol, 3 laatste, -1 geen

  // Leeg, met de dagen vanaf vandaag + page x 28.
  void begin(const char *station, time_t now, int pageNr);
  void add(time_t t, double cm);
  // Na het toevoegen: sorteren, hoog en laag bepalen, getijverschil, springtij en doodtij.
  void finish();
  bool covers(time_t t) const { return t >= dayStart[MARGIN] && t < dayStart[MARGIN + DAYS]; }
  // Dag van dit tijdstip, of -1.
  int dayOf(time_t t) const;
  // Eerste dag vanaf `day` met springtij of doodtij, of -1.
  int next(Kind k, int day) const;
};

// Lokale middernacht van de dag van t, plus `days` dagen (ook goed bij zomertijd).
time_t midnight(time_t t, int days);

}  // namespace getij
