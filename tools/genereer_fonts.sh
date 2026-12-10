#!/usr/bin/env bash
# Genereert de LVGL-lettertypes in src/fonts/ uit Montserrat (SIL Open Font License).
# Vereist Node.js. Draai vanuit de hoofdmap van het project:
#   tools/genereer_fonts.sh
set -euo pipefail
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
( cd "$WORK" && npm init -y >/dev/null && npm install --silent lv_font_conv@1.5.2 @fontsource/montserrat@5.1.0 )
CONV="$WORK/node_modules/.bin/lv_font_conv"
F="$WORK/node_modules/@fontsource/montserrat/files"
OUT=src/fonts
mkdir -p "$OUT"

# Tekst: ASCII, Latin-1 (namen met accenten), middenpunt, echte min, pijlen
TEXT=0x20-0x7E,0xA0-0xFF,0x2013,0x2190-0x2193,0x2212

gen() {  # naam gewicht grootte bereik
  "$CONV" --no-compress --no-prefilter --bpp 4 --format lvgl --lv-include lvgl.h \
    --font "$F/montserrat-latin-$2-normal.woff" -r "$4" --size "$3" -o "$OUT/$1.c" --force-fast-kern-format
}
gen font_m14 500 14 "$TEXT"
gen font_sb15 600 15 "$TEXT"
gen font_sb16 600 16 "$TEXT"
gen font_sb18 600 18 "$TEXT"
gen font_b22 700 22 "$TEXT"
gen font_b24 700 24 "$TEXT"
gen font_xb86 800 86 "0x20,0x2B-0x39,0x2212"
gen font_xb48 800 48 "0x20,0x2B-0x39,0x2212"  # klein scherm (320x240)
# Groter, voor het brede scherm (4.3B)
gen font_m18 500 18 "$TEXT"
gen font_sb20 600 20 "$TEXT"
gen font_sb22 600 22 "$TEXT"
gen font_sb24 600 24 "$TEXT"
gen font_xb112 800 112 "0x20,0x2B-0x39,0x2212"
sed -i "s|$F/||" "$OUT"/*.c   # geen tijdelijke paden in de bestanden
echo "Lettertypes geschreven naar $OUT"
