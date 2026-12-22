#include "plek.h"

#include <ArduinoJson.h>
#include <HTTPClient.h>
#include <WiFiClientSecure.h>

#include "beacondb_ca.h"

namespace plek {

constexpr double MAX_ACCURACY = 5000;  // m; onnauwkeuriger kiest al snel het verkeerde meetpunt

Result locate(const String &networks, double &lat, double &lon) {
  WiFiClientSecure client;
  client.setCACert(BEACONDB_ROOT_CA);
  HTTPClient http;
  http.setTimeout(15000);
  http.useHTTP10(true);
  http.setUserAgent("waterstand-esp32/1.0");  // beaconDB vraagt om een herkenbare naam
  if (!http.begin(client, "https://api.beacondb.net/v1/geolocate")) return Result::Failed;
  http.addHeader("Content-Type", "application/json");
  // Geen schatting op internetadres of zendmast: die zit er soms tientallen kilometers naast
  String body = "{\"considerIp\":false,\"fallbacks\":{\"ipf\":false,\"lacf\":false},\"wifiAccessPoints\":" + networks + "}";
  int status = http.POST(body);
  if (status != 200) {
    char tls[100] = "";
    int tlsCode = status < 0 ? client.lastError(tls, sizeof(tls)) : 0;
    Serial.printf("[plek] status %d, TLS %d %s\n", status, tlsCode, tls);
    http.end();
    return status == 404 ? Result::NotFound : Result::Failed;
  }
  JsonDocument doc;
  DeserializationError err = deserializeJson(doc, http.getString());
  http.end();
  JsonVariantConst la = doc["location"]["lat"], lo = doc["location"]["lng"];
  if (err || !la.is<double>() || !lo.is<double>()) return Result::Failed;
  double accuracy = doc["accuracy"] | 0.0;
  Serial.printf("[plek] gevonden, op %.0f m nauwkeurig\n", accuracy);
  if (accuracy > MAX_ACCURACY || doc["fallback"].is<const char *>()) return Result::NotFound;
  lat = la.as<double>();
  lon = lo.as<double>();
  return Result::Ok;
}

}  // namespace plek
