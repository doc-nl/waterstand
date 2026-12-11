// Kopieer dit bestand naar include/secrets.h en vul je eigen gegevens in.
// secrets.h staat in .gitignore en wordt dus nooit meegecommit.
#pragma once

// Wifi (de ESP32-S3 kan alleen 2,4 GHz; de ESP32-C5 ook 5 GHz)
#define WIFI_SSID     "jouw-netwerk"
#define WIFI_PASSWORD "jouw-wachtwoord"

// Jouw locatie in decimale graden (bijv. uit Google Maps: rechtsklik > coordinaten).
// De firmware kiest het dichtstbijzijnde meetpunt met meting, verwachting en
// astronomisch getij.
#define LOCATION_LAT  52.0
#define LOCATION_LON  4.3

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
