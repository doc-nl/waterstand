// Dit bestand is niet nodig: wifi en je plaats stel je in op het scherm zelf.
// Wil je ze toch vast in de firmware zetten, of een van de andere instellingen wijzigen?
// Kopieer dit bestand dan naar include/secrets.h en haal de // weg voor de regels die je
// invult. secrets.h staat in .gitignore en wordt dus nooit meegecommit.
// Wat je op het scherm kiest gaat voor op wat hier staat.
#pragma once

// Wifi (de ESP32-S3 kan alleen 2,4 GHz; de ESP32-C5 ook 5 GHz)
// #define WIFI_SSID     "jouw-netwerk"
// #define WIFI_PASSWORD "jouw-wachtwoord"

// Jouw locatie in decimale graden (bijv. uit Google Maps: rechtsklik > coordinaten).
// #define LOCATION_LAT  52.0
// #define LOCATION_LON  4.3

// Optioneel: kies zelf een meetpunt in plaats van het dichtstbijzijnde.
// Gebruik een code uit include/stations.h, bijvoorbeeld "hoekvanholland".
// #define STATION_CODE "hoekvanholland"

// Alleen voor het kleine ESP32-C5-scherm: 1 = liggend (standaard), 3 = liggend
// en ondersteboven.
// #define SCHERM_DRAAIING 3

// De firmware controleert het certificaat van Rijkswaterstaat (include/rws_ca.h).
// Werkt het ophalen ooit niet meer met "Kan geen verbinding maken" omdat RWS een
// heel ander certificaat gebruikt, dan kun je tijdelijk deze regel aanzetten
// (versleuteld, maar zonder controle van de server) en een update afwachten.
// #define RWS_TLS_ONGECONTROLEERD
