// Instellingen met standaardwaarden. Je eigen gegevens staan in secrets.h.
#pragma once

#if __has_include("secrets.h")
#include "secrets.h"
#else
#error "include/secrets.h ontbreekt. Kopieer include/secrets.example.h naar include/secrets.h en vul je wifi en locatie in."
#endif

#ifndef STATION_CODE
#define STATION_CODE ""  // leeg = dichtstbijzijnde meetpunt
#endif

// Tijdzone (POSIX-notatie). Standaard Nederland, inclusief zomertijd.
#ifndef TZ_INFO
#define TZ_INFO "CET-1CEST,M3.5.0,M10.5.0/3"
#endif

#ifndef NTP_SERVER_1
#define NTP_SERVER_1 "pool.ntp.org"
#endif
#ifndef NTP_SERVER_2
#define NTP_SERVER_2 "time.google.com"
#endif

// Hoe vaak nieuwe gegevens worden opgehaald (Rijkswaterstaat meet elke 10 minuten).
#ifndef REFRESH_MINUTES
#define REFRESH_MINUTES 5
#endif

// Standaardhelderheid van het scherm in procenten (10-100). Aan te passen via de
// instellingen op het scherm; de laatste keuze wordt onthouden.
#ifndef BACKLIGHT_PERCENT
#define BACKLIGHT_PERCENT 80
#endif

// Standaardvenster van de grafiek in uren (1-24). Aan te passen via het scherm;
// de laatste keuze wordt onthouden.
#ifndef DEFAULT_HOURS_BACK
#define DEFAULT_HOURS_BACK 12
#endif
#ifndef DEFAULT_HOURS_AHEAD
#define DEFAULT_HOURS_AHEAD 12
#endif

// Nachtmodus (aan of uit te zetten in de instellingen op het scherm): tussen deze
// uren wordt alles rood en gaat de helderheid naar NIGHT_BRIGHTNESS procent. Een
// tik geeft NIGHT_WAKE_SECONDS seconden de gewone kleuren en helderheid.
#ifndef NIGHT_START_HOUR
#define NIGHT_START_HOUR 23
#endif
#ifndef NIGHT_END_HOUR
#define NIGHT_END_HOUR 7
#endif
#ifndef NIGHT_BRIGHTNESS
#define NIGHT_BRIGHTNESS 20
#endif
#ifndef NIGHT_WAKE_SECONDS
#define NIGHT_WAKE_SECONDS 30
#endif
