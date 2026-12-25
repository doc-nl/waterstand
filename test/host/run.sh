#!/usr/bin/env bash
# Bouwt en draait de pc-tests. Vereist een C/C++-compiler en lokale kopieen van
# LVGL 8.3.11 en ArduinoJson 7:
#   LVGL_DIR=~/src/lvgl ARDUINOJSON_DIR=~/src/ArduinoJson ./run.sh
#   ARDUINOJSON_DIR=~/src/ArduinoJson ./run.sh logica   # alleen de snelle logica-tests, zonder LVGL
set -euo pipefail
cd "$(dirname "$0")"
# Na een keer "pio run" staan LVGL en ArduinoJson al in .pio/libdeps; dan is niets in te stellen.
PIO_LIBS=../../.pio/libdeps/waveshare-2_8c
if [ -z "${LVGL_DIR:-}" ] && [ -d "$PIO_LIBS/lvgl" ]; then LVGL_DIR="$(cd "$PIO_LIBS/lvgl" && pwd)"; fi
if [ -z "${ARDUINOJSON_DIR:-}" ] && [ -d "$PIO_LIBS/ArduinoJson" ]; then ARDUINOJSON_DIR="$(cd "$PIO_LIBS/ArduinoJson" && pwd)"; fi
: "${ARDUINOJSON_DIR:?zet ARDUINOJSON_DIR naar een map met ArduinoJson 7}"
ROOT=../..
BUILD=build
mkdir -p "$BUILD"

# Logica zonder LVGL: snel, en met AddressSanitizer en UBSan om geheugenfouten te vangen.
SAN=(-fsanitize=address,undefined -fno-omit-frame-pointer)
c++ -std=c++17 -O1 -g -Wall -Wextra -Wno-maybe-uninitialized -DLOGIC_MAIN "${SAN[@]}" -I. -I"$ROOT/include" -I"$ROOT/src" -isystem "$ARDUINOJSON_DIR/src" \
  test_logic.cpp "$ROOT/src/waterdata.cpp" "$ROOT/src/astro.cpp" "$ROOT/src/getij.cpp" "$ROOT/src/taal.cpp" -lm -o "$BUILD/logic_tests"
"$BUILD/logic_tests"
[ "${1:-}" = "logica" ] && exit 0

: "${LVGL_DIR:?zet LVGL_DIR naar een map met LVGL 8.3.11}"
mkdir -p "$BUILD/lvgl"
FLAGS=(-O1 -DLV_CONF_INCLUDE_SIMPLE -I. -I"$ROOT/include" -I"$ROOT/src" -I"$LVGL_DIR/.." -I"$LVGL_DIR" -I"$ARDUINOJSON_DIR/src")
if [ ! -f "$BUILD/liblvgl.a" ]; then
  echo "LVGL bouwen..."
  find "$LVGL_DIR/src" -name '*.c' | while read -r f; do
    o="$BUILD/lvgl/$(echo "$f" | sed 's|/|_|g').o"
    cc -c "${FLAGS[@]}" "$f" -o "$o"
  done
  ar rcs "$BUILD/liblvgl.a" "$BUILD"/lvgl/*.o
fi
mkdir -p "$BUILD/fonts"
for f in "$ROOT"/src/fonts/*.c; do
  cc -c "${FLAGS[@]}" "$f" -o "$BUILD/fonts/$(basename "$f" .c).o"
done
c++ -std=c++17 -Wall -Wextra "${FLAGS[@]}" test_main.cpp test_logic.cpp "$ROOT/src/ui.cpp" "$ROOT/src/ui_instellen.cpp" "$ROOT/src/ui_kalender.cpp" "$ROOT/src/plaatsen.cpp" "$ROOT/src/waterdata.cpp" "$ROOT/src/astro.cpp" "$ROOT/src/getij.cpp" "$ROOT/src/taal.cpp" "$BUILD"/fonts/*.o \
  "$BUILD/liblvgl.a" -lm -o "$BUILD/tests"
"$BUILD/tests" ../fixtures
SCHERM=breed "$BUILD/tests" ../fixtures  # zelfde tests op het brede 800x480 scherm
SCHERM=klein "$BUILD/tests" ../fixtures  # en op het kleine 320x240 scherm
# De nieuwe schermen ook in het Engels
for s in rond breed klein; do TAAL=en SCHERM=$s "$BUILD/tests" ../fixtures; done
