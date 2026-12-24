#!/bin/bash
# Schermafdrukken voor de App Store, in de simulator, in het Nederlands en het Engels.
# Hoek van Holland, statusbalk 9:41, donderdag 26 november 2026 (springtij, twee dagen na volle maan),
# met echte gegevens van Rijkswaterstaat en Open-Meteo.
#
# De app zelf blijft ongewijzigd: de demostand (tools/screenshots/) komt alleen in een tijdelijke kopie.
# De widgets vragen in die kopie niet om de locatie: anders staat dat venster van iOS over elke afdruk.
#
# Gebruik (op een Mac met Xcode), vanuit de map ios/:
#   tools/screenshots.sh                     # iPhone 6,9" en iPad 13", NL en EN
#   tools/screenshots.sh iphone              # alleen iPhone
#   TALEN=en ALLEEN=05 tools/screenshots.sh  # alleen Engels, alleen scherm 05
#   UIT=~/Desktop/shots tools/screenshots.sh
#
# Het script maakt eigen, tijdelijke simulators en gooit die na afloop weg; je eigen simulators blijven ongemoeid.
# Daarna: python3 tools/screenshots/afwerken.py <map> (alfakanaal eruit, iPad-statusbalk; vraagt Pillow).
#
# Formaten: iPhone 6,9" = 1320 x 2868 (Pro Max), iPad 13" = 2064 x 2752 (iPad Pro 13").
set -euo pipefail
cd "$(dirname "$0")/.."
IOS="$PWD"

DEMO="${DEMO:-2026-11-26T09:41:00+01:00}"
STATUSTIJD="${DEMO%+*}.000+${DEMO##*+}"   # simctl status_bar wil milliseconden
UIT="${UIT:-$IOS/appstore/screenshots}"
TALEN="${TALEN:-nl en}"
ALLEEN="${ALLEEN:-}"
BUNDLE=io.github.docnl.waterstand
LOC="51.9790,4.1330"   # Hoek van Holland (dorp), ongeveer 1 km van het meetpunt
WACHT="${WACHT:-10}"   # seconden na starten (ophalen bij Rijkswaterstaat)
WELKE="${1:-alle}"

WERK="${WERK:-$(mktemp -d)}"
echo "== Kopie met demostand in $WERK"
rm -rf "$WERK/ios"
mkdir -p "$WERK/ios"
rsync -a --exclude build --exclude appstore "$IOS/" "$WERK/ios/"
patch -s -p1 -d "$WERK/ios" < "$IOS/tools/screenshots/demo.patch"
cp "$IOS"/tools/screenshots/Demo.swift "$IOS"/tools/screenshots/DemoWidgets.swift "$WERK/ios/Waterstand/"
# Melding bestaat ook in de app (Melding.swift); in de kopie van de widgetweergaven heet hij daarom anders
perl -pe 's/\bMelding\b/WidgetMelding/g' "$IOS/WaterstandWidget/Views.swift" > "$WERK/ios/Waterstand/DemoWidgetViews.swift"

echo "== Bouwen voor de simulator"
xcodebuild -project "$WERK/ios/Waterstand.xcodeproj" -scheme Waterstand -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$WERK/build" \
  CODE_SIGNING_ALLOWED=NO -quiet build
APP="$WERK/build/Build/Products/Debug-iphonesimulator/Waterstand.app"

# Nieuwe simulator van het toestel waarvan de naam op het patroon past (het nieuwste, met de nieuwste iOS die dat kan)
EIGEN=()
opruimen() {
  for u in ${EIGEN[@]+"${EIGEN[@]}"}; do
    xcrun simctl shutdown "$u" 2>/dev/null || true
    xcrun simctl delete "$u" 2>/dev/null || true
  done
}
trap opruimen EXIT

maak() {  # patroon; zet de udid in S
  local keuze
  keuze=$(xcrun simctl list runtimes available -j | python3 -c '
import json, re, sys
pat = re.compile(sys.argv[1])
best = None
for r in json.load(sys.stdin)["runtimes"]:
    if r.get("platform") != "iOS": continue
    versie = [int(x) for x in r["version"].split(".")]
    for d in r.get("supportedDeviceTypes", []):
        m = pat.search(d["name"])
        if not m: continue
        nummers = [int(x) for x in re.findall(r"\d+", d["name"])]
        if best is None or (versie, nummers) > best[0]: best = ((versie, nummers), d["identifier"], r["identifier"])
print(*(best[1:] if best else ()))' "$1")
  [ -n "$keuze" ] || { echo "Geen geschikte simulator voor $1 (Xcode → Settings → Components)"; exit 1; }
  S=$(xcrun simctl create "Waterstand schermafdrukken" $keuze)
  EIGEN+=("$S")
  echo "== Tijdelijke simulator: $keuze"
}

start() {  # taal, naam (of - voor opwarmen), extra argumenten...
  local t=$1 naam=$2; shift 2
  if [ "$naam" != "-" ] && [ -n "$ALLEEN" ] && [[ "$naam" != "$ALLEEN"* ]]; then return 0; fi
  local loc=nl_NL
  [ "$t" = en ] && loc=en_GB
  xcrun simctl terminate "$U" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$U" "$BUNDLE" -demo "$DEMO" -taal "$t" -AppleLanguages "($t)" -AppleLocale "$loc" "$@" >/dev/null
  sleep "$WACHT"
  [ "$naam" = "-" ] && return 0
  mkdir -p "$UIT/$t"
  xcrun simctl io "$U" screenshot --type=png "$UIT/$t/$P-$naam.png" >/dev/null 2>&1
  echo "   $t/$P-$naam.png"
}

reeks() {  # udid, voorvoegsel
  U=$1 P=$2
  echo "== $P ($U)"
  xcrun simctl boot "$U" 2>/dev/null || true
  xcrun simctl bootstatus "$U" -b >/dev/null
  xcrun simctl ui "$U" appearance dark
  xcrun simctl status_bar "$U" override --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
  # De tijd apart en als laatste: samen met andere opties toont de iPad de verkeerde weekdag
  xcrun simctl status_bar "$U" override --time "$STATUSTIJD"
  xcrun simctl install "$U" "$APP"
  xcrun simctl privacy "$U" grant location "$BUNDLE"
  xcrun simctl location "$U" set "$LOC"
  for T in $TALEN; do
    start "$T" -          # opwarmen: locatie bepalen en bewaren
    start "$T" 01-hoofdscherm
    start "$T" 02-cursor-hoogwater -demoCursor 5.82
    WACHT=$((WACHT + 5)) start "$T" 03-getijkalender -demoScherm kalender
    start "$T" 04-alarm-eigen-niveau -warn 100 -warnCustom 100
    WACHT=$((WACHT + 5)) start "$T" 05-widgets -demoScherm widgets
    start "$T" 06-alat-waterdiepte -alat YES -chartDepth 250
    WACHT=$((WACHT + 5)) start "$T" 07-zon-en-maan -demoScherm maan
    WACHT=$((WACHT + 5)) start "$T" 08-kaart -demoScherm kaart
    start "$T" 09-nachtmodus -night 1
    WACHT=$((WACHT + 5)) start "$T" 10-wind-en-water -demoScherm extra
  done
}

if [ "$WELKE" = alle ] || [ "$WELKE" = iphone ]; then
  maak '^iPhone \d+ Pro Max$'
  reeks "$S" iphone
fi
if [ "$WELKE" = alle ] || [ "$WELKE" = ipad ]; then
  maak '^iPad Pro 13'
  reeks "$S" ipad
fi
echo "Klaar: $UIT"
