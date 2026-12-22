#include "netwerk.h"

#include <Arduino.h>
#include <WiFi.h>

#include "config.h"
#include "ui_instellen.h"

namespace netwerk {

namespace {

constexpr uint32_t CONNECT_TIMEOUT = 25000;  // ms, met het ophalen van een adres erbij
constexpr uint32_t WRONG_AFTER = 8000;       // een enkele afwijzing kan toeval zijn

Preferences *store = nullptr;
char savedSsid[33] = "", savedPass[65] = "";
char trySsid[33] = "", tryPass[65] = "";
volatile bool haveNetwork = false;
bool scanning = false, trying = false;
void (*nearbyDone)(const String &) = nullptr;  // het zoeken is voor de plek, niet voor de lijst
uint32_t tryStart = 0;
int scanRetries = 0;
uint32_t scanRetryAt = 0;
// Gezet door wifi-gebeurtenissen (andere taak)
volatile bool gotIp = false;
volatile int authFailures = 0;
volatile bool notFound = false;

void onEvent(arduino_event_id_t event, arduino_event_info_t info) {
  if (event == ARDUINO_EVENT_WIFI_STA_GOT_IP) {
    gotIp = true;
  } else if (event == ARDUINO_EVENT_WIFI_STA_DISCONNECTED) {
    gotIp = false;
    int reason = info.wifi_sta_disconnected.reason;
    Serial.printf("[wifi] verbroken, reden %d\n", reason);
    if (reason == WIFI_REASON_AUTH_FAIL || reason == WIFI_REASON_4WAY_HANDSHAKE_TIMEOUT ||
        reason == WIFI_REASON_HANDSHAKE_TIMEOUT)
      authFailures = authFailures + 1;
    if (reason == WIFI_REASON_NO_AP_FOUND) notFound = true;
  }
}

void start(const char *ssid, const char *pass) {
  WiFi.setAutoReconnect(true);
  WiFi.begin(ssid, *pass ? pass : nullptr);
}

void finish(ui::WifiResult result) {
  trying = false;
  if (result == ui::WifiResult::Connected) {
    strlcpy(savedSsid, trySsid, sizeof(savedSsid));
    strlcpy(savedPass, tryPass, sizeof(savedPass));
    store->putString("wifi", savedSsid);
    store->putString("wifiww", savedPass);
    haveNetwork = true;
  } else {
    WiFi.setAutoReconnect(false);
    WiFi.disconnect();
  }
  memset(tryPass, 0, sizeof(tryPass));
  ui::setWifiResult(result);
}

// Uitkomst van het zoeken: elke naam een keer (het sterkste punt), sterkste eerst.
void deliver(int found) {
  static ui::WifiNetwork nets[24];
  const int max = sizeof(nets) / sizeof(nets[0]);
  int n = 0;
  for (int i = 0; i < found; ++i) {
    String name = WiFi.SSID(i);
    if (!name.length()) continue;  // verborgen netwerk
    ui::WifiNetwork w;
    strlcpy(w.ssid, name.c_str(), sizeof(w.ssid));
    w.rssi = (int8_t)WiFi.RSSI(i);
    w.open = WiFi.encryptionType(i) == WIFI_AUTH_OPEN;
    int same = 0;
    while (same < n && strcmp(nets[same].ssid, w.ssid) != 0) ++same;
    if (same < n && nets[same].rssi >= w.rssi) continue;
    // Invoegen op sterkte; `same` is de plek die vrijkomt (of een nieuwe achteraan)
    if (same == n) {
      if (n < max) ++n;
      else if (nets[max - 1].rssi >= w.rssi) continue;
      else same = max - 1;
    }
    int at = same;
    for (; at > 0 && nets[at - 1].rssi < w.rssi; --at) nets[at] = nets[at - 1];
    nets[at] = w;
  }
  WiFi.scanDelete();
  Serial.printf("[wifi] %d netwerken gevonden\n", n);
  ui::setWifiNetworks(nets, n);
}

// Netwerken voor beaconDB. Die vraagt er minstens twee, en geen verborgen netwerken of netwerken
// waarvan de eigenaar met _nomap aangeeft niet mee te doen.
String nearbyJson(int found) {
  String json = "[";
  int n = 0;
  for (int i = 0; i < found && n < 20; ++i) {  // sterkste eerst
    String name = WiFi.SSID(i);
    if (!name.length() || name.endsWith("_nomap")) continue;
    if (n++) json += ',';
    json += "{\"macAddress\":\"" + WiFi.BSSIDstr(i) + "\",\"signalStrength\":" + String(WiFi.RSSI(i)) + "}";
  }
  WiFi.scanDelete();
  Serial.printf("[plek] %d bruikbare netwerken\n", n);
  return n >= 2 ? json + "]" : String();
}

void startScan() {
  WiFi.scanDelete();
  WiFi.scanNetworks(true);
  scanRetries = 4;
  scanRetryAt = millis();
  scanning = true;
}

}  // namespace

const char *begin(Preferences &prefs) {
  store = &prefs;
  strlcpy(savedSsid, WIFI_SSID, sizeof(savedSsid));
  strlcpy(savedPass, WIFI_PASSWORD, sizeof(savedPass));
  if (prefs.isKey("wifi")) {
    prefs.getString("wifi", savedSsid, sizeof(savedSsid));
    savedPass[0] = 0;
    prefs.getString("wifiww", savedPass, sizeof(savedPass));
  }
  haveNetwork = savedSsid[0] != 0;
  WiFi.persistent(false);  // wij bewaren het zelf, en alleen als het werkt
  WiFi.onEvent(onEvent);
  WiFi.mode(WIFI_STA);
  if (haveNetwork) start(savedSsid, savedPass);
  return savedSsid;
}

bool configured() { return haveNetwork; }

void scan() {
  trying = false;
  if (WiFi.status() != WL_CONNECTED) {  // zoeken kan niet terwijl hij probeert te verbinden
    WiFi.setAutoReconnect(false);
    WiFi.disconnect();
  }
  nearbyDone = nullptr;
  startScan();
}

void scanNearby(void (*done)(const String &)) {
  nearbyDone = done;
  startScan();
}

void connect(const char *ssid, const char *password) {
  scanning = false;
  strlcpy(trySsid, ssid, sizeof(trySsid));
  strlcpy(tryPass, password, sizeof(tryPass));
  WiFi.setAutoReconnect(false);
  WiFi.disconnect(false, false, 1000);  // wacht tot de oude verbinding echt weg is
  gotIp = false;
  authFailures = 0;
  notFound = false;
  Serial.printf("[wifi] verbinden met %s\n", trySsid);
  start(trySsid, tryPass);
  trying = true;
  tryStart = millis();
}

void cancel() {
  scanning = false;
  trying = false;
  if (!haveNetwork) return;
  if (WiFi.status() == WL_CONNECTED && WiFi.SSID() == savedSsid) return;
  WiFi.disconnect();
  start(savedSsid, savedPass);
}

void poll() {
  if (scanning) {
    int n = WiFi.scanComplete();
    if (n == WIFI_SCAN_FAILED && scanRetries > 0) {  // vlak na het verbreken lukt zoeken soms nog niet
      if (millis() - scanRetryAt >= 700) {
        --scanRetries;
        scanRetryAt = millis();
        WiFi.scanNetworks(true);
      }
    } else if (n != WIFI_SCAN_RUNNING) {
      scanning = false;
      if (nearbyDone) nearbyDone(n < 0 ? String() : nearbyJson(n));
      else if (n < 0) ui::setWifiNetworks(nullptr, -1);
      else deliver(n);
    }
  }
  if (trying) {
    uint32_t elapsed = millis() - tryStart;
    if (gotIp && WiFi.status() == WL_CONNECTED) finish(ui::WifiResult::Connected);
    else if (authFailures >= 2 || (authFailures && elapsed > WRONG_AFTER)) finish(ui::WifiResult::WrongPassword);
    else if (elapsed > CONNECT_TIMEOUT) finish(notFound ? ui::WifiResult::NotFound : ui::WifiResult::Failed);
  }
}

}  // namespace netwerk
