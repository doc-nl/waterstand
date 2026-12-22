// Wifi: verbinden met het bewaarde netwerk, netwerken zoeken en een nieuw netwerk proberen.
// Een nieuw netwerk wordt pas bewaard als het verbinden gelukt is. Aanroepen vanuit setup() en
// loop(); alleen configured() mag ook vanuit een andere taak.
#pragma once

#include <Preferences.h>

namespace netwerk {

// Verbindt met het netwerk dat op het scherm is ingesteld, anders met WIFI_SSID uit secrets.h.
// Geeft de naam terug, "" als er nog niets is ingesteld.
const char *begin(Preferences &prefs);

bool configured();

// Voor het instelscherm (ui::SetupCallbacks). De uitkomst volgt via ui::setWifiNetworks en
// ui::setWifiResult, vanuit poll().
void scan();
void connect(const char *ssid, const char *password);
void cancel();  // gesloten zonder nieuw netwerk: terug naar het bewaarde
void poll();    // elke loop()

}  // namespace netwerk
