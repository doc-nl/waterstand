// Wind bij het meetpunt (Open-Meteo): antwoord verwerken en omrekenen. Los van wifi/HTTP, zodat
// het ook op een pc te testen is. Zelfde regels als Wind in de apps.
#pragma once

#include <ArduinoJson.h>
#include <math.h>

#include "waterdata.h"

namespace wind {

// Leest "current" en "hourly". Geeft false als de huidige wind ontbreekt.
inline bool parse(const JsonDocument &doc, waterdata::Wind &out) {
  out = waterdata::Wind();
  JsonObjectConst cur = doc["current"];
  if (!cur["time"].is<long>() || !cur["wind_speed_10m"].is<float>() || !cur["wind_direction_10m"].is<float>())
    return false;
  waterdata::WindHour now;
  now.time = cur["time"].as<long>();
  now.speed = cur["wind_speed_10m"];
  now.from = cur["wind_direction_10m"];
  now.gust = cur["wind_gusts_10m"] | now.speed;
  if (now.gust < now.speed) now.gust = now.speed;
  out.now = now;
  out.valid = true;

  JsonObjectConst h = doc["hourly"];
  JsonArrayConst times = h["time"], speeds = h["wind_speed_10m"], dirs = h["wind_direction_10m"],
                 gusts = h["wind_gusts_10m"];
  time_t next = now.time + 3 * 3600;
  const time_t end = now.time + 12 * 3600;
  for (size_t i = 0; i < times.size(); ++i) {
    if (!speeds[i].is<float>() || !dirs[i].is<float>()) continue;
    waterdata::WindHour w;
    w.time = times[i].as<long>();
    w.speed = speeds[i];
    w.from = dirs[i];
    w.gust = gusts[i] | w.speed;
    if (w.time > now.time && w.time <= end && w.gust > out.maxGust.gust) out.maxGust = w;
    // Om de drie uur een verwachting, twaalf uur vooruit
    if (out.aheadCount < waterdata::WIND_AHEAD && w.time >= next - 1800 && w.time <= end + 1800) {
      out.ahead[out.aheadCount++] = w;
      next = w.time + 3 * 3600;
    }
  }
  return true;
}

// Windkracht in Beaufort uit m/s (grenzen van het KNMI).
inline int beaufort(float ms) {
  const float LIMITS[12] = {0.3f, 1.6f, 3.4f, 5.5f, 8.0f, 10.8f, 13.9f, 17.2f, 20.8f, 24.5f, 28.5f, 32.7f};
  int b = 0;
  for (float l : LIMITS)
    if (ms >= l) ++b;
  return b;
}

// Windrichting in acht streken (Nederlands): waar de wind vandaan komt.
inline const char *compass(float deg) {
  static const char *const NAMES[8] = {"N", "NO", "O", "ZO", "Z", "ZW", "W", "NW"};
  double d = fmod(deg, 360);
  if (d < 0) d += 360;
  return NAMES[(int)((d + 22.5) / 45) % 8];
}

// Stoten noemen we pas als ze minstens 2 Beaufort boven de gemiddelde wind liggen.
inline bool gustsMatter(const waterdata::WindHour &w) { return beaufort(w.gust) >= beaufort(w.speed) + 2; }

}  // namespace wind
