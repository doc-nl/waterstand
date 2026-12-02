// Minimale vervanger van Arduino.h om LVGL en de UI op een pc te bouwen.
#pragma once
#include <stdint.h>
#include <time.h>
static inline uint32_t millis() {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (uint32_t)(ts.tv_sec * 1000 + ts.tv_nsec / 1000000);
}
