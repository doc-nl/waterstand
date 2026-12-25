// Schermen om wifi en plaats in te stellen: netwerk kiezen, wachtwoord typen en je plaats op
// naam zoeken. De verbinding zelf regelt netwerk.cpp; dit is alleen de bediening.
#pragma once

#include <stdint.h>

namespace ui {

struct WifiNetwork {
  char ssid[33];
  int8_t rssi;  // sterkte in dBm
  bool open;    // zonder wachtwoord
};

enum class WifiResult { Connected, WrongPassword, NotFound, Failed };

struct SetupCallbacks {
  void (*scan)() = nullptr;                                    // netwerken zoeken -> setWifiNetworks
  void (*connect)(const char *ssid, const char *pass) = nullptr;  // verbinden -> setWifiResult
  void (*closed)() = nullptr;                                  // gesloten zonder nieuwe verbinding
  void (*locate)() = nullptr;                                  // plek bepalen -> setLocateResult
  void (*languageChanged)(int taal) = nullptr;                 // andere taal (alleen bij de eerste start)
  void (*placeChanged)(const char *name, double lat, double lon) = nullptr;
};
void setSetupCallbacks(const SetupCallbacks &callbacks);

// Opent de keuze van het wifinetwerk. Is er nog geen plaats, dan volgt die na het verbinden.
void openWifiSetup();
void openPlaceSetup();
bool setupVisible();

// Gevonden netwerken, sterkste eerst. count < 0: zoeken mislukt.
void setWifiNetworks(const WifiNetwork *list, int count);
void setWifiResult(WifiResult result);

// Uitkomst van het bepalen van de plek. name = nullptr: niet gelukt; notFound: de dienst kent
// de netwerken hier niet (anders was er geen verbinding).
void setLocateResult(const char *name, double lat, double lon, bool notFound);

// Ingestelde waarden, "" = nog niet ingesteld (ook te zien in de instellingen).
void setWifiName(const char *ssid);
void setPlaceName(const char *name);
const char *wifiName();
const char *placeName();

}  // namespace ui
