// Instellingen met standaardwaarden. Wifi en plaats stel je in op het scherm; wie wil kan
// ze (en alles hieronder) vast invullen in secrets.h, zie secrets.example.h.
#pragma once

#if __has_include("secrets.h")
#include "secrets.h"
#endif

#ifndef WIFI_SSID
#define WIFI_SSID ""  // leeg = kiezen op het scherm
#endif
#ifndef WIFI_PASSWORD
#define WIFI_PASSWORD ""
#endif

#ifndef STATION_CODE
#define STATION_CODE ""  // leeg = dichtstbijzijnde meetpunt
#endif

// Taal bij de eerste start: 0 = Nederlands, 1 = Engels. Aan te passen op het scherm.
#ifndef TAAL_STANDAARD
#define TAAL_STANDAARD 0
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

// Nachtmodus (Uit / Aan / Auto in de instellingen op het scherm; Auto = van
// zonsondergang tot zonsopgang op je plaats): alles wordt rood en de
// helderheid gaat naar NIGHT_BRIGHTNESS procent. Een tik geeft NIGHT_WAKE_SECONDS
// seconden de gewone kleuren en helderheid.
#ifndef NIGHT_BRIGHTNESS
#define NIGHT_BRIGHTNESS 20
#endif
#ifndef NIGHT_WAKE_SECONDS
#define NIGHT_WAKE_SECONDS 30
#endif
