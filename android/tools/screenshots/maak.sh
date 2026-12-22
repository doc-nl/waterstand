#!/usr/bin/env bash
# Schermafdrukken voor Google Play zonder emulator (Robolectric), in het Nederlands en het Engels.
# Hoek van Holland, donderdag 26 november 2026 09:41, echte gegevens van Rijkswaterstaat, 1080 x 2160
# (Google Play: de lange zijde hooguit 2x de korte).
#
#   tools/screenshots/maak.sh              alles, naar build/screenshots/uit/<taal>/
#   ALLEEN=05 tools/screenshots/maak.sh    alleen scherm 05
#   SCHERM=w360dp-h720dp-night-xxhdpi ...  ander schermformaat, om de opmaak te testen
#
# Nodig: JDK 17+, gradle, aapt2 (Ubuntu: android-sdk-build-tools) en
#   ANDROID_JAR  android.jar van android-35 (om tegen te compileren)
#   RES_JAR      android.jar van android-33 (als je aapt2 te oud is voor 35)
#   WIND         optioneel: json van historical-forecast-api.open-meteo.com (zie Shots.java); zonder dat
#                bestand staat er geen wind op de afdrukken, want de app vraagt anders de wind van vandaag
set -euo pipefail
HIER="$(cd "$(dirname "$0")" && pwd)"
APP="$(cd "$HIER/../.." && pwd)"
WERK="${WERK:-$APP/build/screenshots}"
: "${ANDROID_JAR:?zet ANDROID_JAR op android-35/android.jar}"
mkdir -p "$WERK/res/gen" "$WERK/monitor"

# 1. androidx.test:monitor zelf bouwen: staat alleen op Google Maven, dat niet overal bereikbaar is
if [ ! -f "$WERK/monitor.jar" ]; then
  M="$WERK/monitor"
  [ -d "$M/bron" ] || git clone -q --depth 1 -b axt_2024_05_30 https://github.com/android/android-test "$M/bron"
  rm -rf "$M/src" "$M/uit" "$M/uit2"
  mkdir -p "$M/src" "$M/uit" "$M/uit2"
  cp -r "$M/bron"/runner/monitor/java/* "$M/bron"/espresso/idling_resource/java/* "$HIER"/monitor-stubs/* "$M/src/"
  RT="$M/src/androidx/test/internal/runner/runtime/ExposedInstrumentationApi.java"
  mv "$RT" "$M/ExposedInstrumentationApi.java"
  javac -nowarn -d "$M/uit" -cp "$ANDROID_JAR" $(find "$M/src" -name '*.java')
  # Bij het draaien de echte klasse in plaats van de variant om tegen te compileren
  javac -nowarn -d "$M/uit2" -cp "$ANDROID_JAR:$M/uit" "$M/ExposedInstrumentationApi.java"
  cp -r "$M/uit2"/* "$M/uit/"
  jar cf "$WERK/monitor.jar" -C "$M/uit" .
fi

# 2. Resources
sed 's#<manifest #<manifest package="io.github.docnl.waterstand" #' "$APP/app/src/main/AndroidManifest.xml" > "$WERK/res/AndroidManifest.xml"
aapt2 compile --dir "$APP/app/src/main/res" -o "$WERK/res/res.zip"
aapt2 link -I "${RES_JAR:-$ANDROID_JAR}" --manifest "$WERK/res/AndroidManifest.xml" --java "$WERK/res/gen" \
  --min-sdk-version 26 --target-sdk-version 34 --auto-add-overlay -o "$WERK/res/res.apk" "$WERK/res/res.zip"
mkdir -p "$WERK/res/config/com/android/tools"
cat > "$WERK/res/config/com/android/tools/test_config.properties" <<EOF
android_merged_manifest=$WERK/res/AndroidManifest.xml
android_resource_apk=$WERK/res/res.apk
android_custom_package=io.github.docnl.waterstand
EOF

# 3. Tekenen
rm -rf "$WERK/project"
mkdir -p "$WERK/project/src/test/java/io/github/docnl/waterstand"
cp "$HIER"/build.gradle "$HIER"/settings.gradle "$WERK/project/"
cp "$HIER/Shots.java" "$WERK/project/src/test/java/io/github/docnl/waterstand/"
cd "$WERK/project"
gradle -q test --no-daemon -Dshots.app="$APP" -Dshots.werk="$WERK" -Dshots.androidJar="$ANDROID_JAR" \
  -Dshots.out="$WERK/uit" -Dshots.only="${ALLEEN:-}" -Dshots.wind="${WIND:-}" -Dshots.scherm="${SCHERM:-}"
echo "Klaar: $WERK/uit"
