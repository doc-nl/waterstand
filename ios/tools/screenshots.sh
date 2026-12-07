#!/bin/bash
# Schermafdrukken voor de App Store, in de simulator, met de demostand van de app (Demo.swift).
# Hoek van Holland, statusbalk 9:41, donderdag 26 november 2026 (springtij, twee dagen na volle maan).
# De gegevens komen echt van Rijkswaterstaat (die bewaart ook oude verwachtingen).
#
# Gebruik (op een Mac met Xcode), vanuit de map ios/:
#   tools/screenshots.sh                 # iPhone 6,9" en iPad 13"
#   tools/screenshots.sh iphone          # alleen iPhone
#   UIT=~/Desktop/shots tools/screenshots.sh
#
# Formaten: iPhone 6,9" = 1320 x 2868 (bijv. iPhone 17 Pro Max), iPad 13" = 2064 x 2752 (iPad Pro 13").
set -euo pipefail
cd "$(dirname "$0")/.."

DEMO="${DEMO:-2026-11-26T09:41:00+01:00}"
STATUSTIJD="${DEMO%+*}.000+${DEMO##*+}"   # simctl status_bar wil milliseconden
UIT="${UIT:-$PWD/appstore/screenshots}"
BUNDLE=io.github.docnl.waterstand
LOC="51.9790,4.1330"   # Hoek van Holland (dorp), ongeveer 1 km van het meetpunt
WACHT="${WACHT:-9}"    # seconden na starten (ophalen bij RWS)
WELKE="${1:-alle}"

echo "== Bouwen voor de simulator"
xcodebuild -project Waterstand.xcodeproj -scheme Waterstand -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/screenshots \
  CODE_SIGNING_ALLOWED=NO -quiet build
APP=build/screenshots/Build/Products/Debug-iphonesimulator/Waterstand.app

# Eerste beschikbare simulator waarvan de naam op het patroon past
zoek() {
  xcrun simctl list devices available -j | python3 -c '
import json, re, sys
pat = re.compile(sys.argv[1])
best = None
for runtime, devs in json.load(sys.stdin)["devices"].items():
    if "iOS" not in runtime: continue
    for d in devs:
        if pat.search(d["name"]): best = d["udid"]   # laatste = nieuwste iOS
print(best or "")' "$1"
}

start() {  # udid, naam, extra argumenten...
  local udid=$1 naam=$2; shift 2
  xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$udid" "$BUNDLE" -demo "$DEMO" -AppleLanguages "(nl)" -AppleLocale nl_NL "$@" >/dev/null
  sleep "$WACHT"
  [ "$naam" = "-" ] && return
  xcrun simctl io "$udid" screenshot --type=png "$UIT/$naam.png" >/dev/null
  echo "   $naam.png"
}

reeks() {  # udid, voorvoegsel
  local u=$1 p=$2
  echo "== $p ($u)"
  xcrun simctl boot "$u" 2>/dev/null || true
  xcrun simctl bootstatus "$u" -b >/dev/null
  open -a Simulator 2>/dev/null || true
  xcrun simctl ui "$u" appearance dark
  xcrun simctl status_bar "$u" override --time "$STATUSTIJD" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
  xcrun simctl install "$u" "$APP"
  xcrun simctl privacy "$u" grant location "$BUNDLE"
  xcrun simctl location "$u" set "$LOC"
  start "$u" - -ahead2 12          # opwarmen: locatie bepalen en bewaren
  start "$u" "$p-1-hoofdscherm"
  start "$u" "$p-2-cursor-hoogwater" -demoCursor 5.98
  start "$u" "$p-3-alarm-eigen-niveau" -warn 100 -warnCustom 100
  start "$u" "$p-4-twee-dagen" -back2 24 -ahead2 24
  WACHT=$((WACHT + 6)) start "$u" "$p-5-zon-en-maan" -demoScherm maan
  start "$u" "$p-6-temperatuur-afvoer" -demoScherm extra
  start "$u" "$p-7-meetpunt-kiezen" -demoScherm meetpunt
  start "$u" "$p-8-nachtmodus" -night 1
  start "$u" "$p-9-instellingen" -demoScherm instellingen
  xcrun simctl terminate "$u" "$BUNDLE" 2>/dev/null || true
  xcrun simctl status_bar "$u" clear
}

mkdir -p "$UIT"
if [ "$WELKE" = alle ] || [ "$WELKE" = iphone ]; then
  U=$(zoek '^iPhone \d+ Pro Max$')
  [ -n "$U" ] || { echo "Geen iPhone Pro Max-simulator gevonden (Xcode → Settings → Components)"; exit 1; }
  reeks "$U" iphone
fi
if [ "$WELKE" = alle ] || [ "$WELKE" = ipad ]; then
  U=$(zoek '^iPad Pro 13')
  [ -n "$U" ] || { echo "Geen iPad Pro 13-inch-simulator gevonden"; exit 1; }
  reeks "$U" ipad
fi
echo "Klaar: $UIT"
