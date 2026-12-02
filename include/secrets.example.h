// Kopieer dit bestand naar include/secrets.h en vul je eigen gegevens in.
// secrets.h staat in .gitignore en wordt dus nooit meegecommit.
#pragma once

// Wifi (alleen 2,4 GHz; de ESP32-S3 ondersteunt geen 5 GHz)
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
