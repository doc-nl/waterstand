#!/usr/bin/env bash
# Bouwt de .apk zonder Gradle of Android Studio, met losse Android-tools.
# Gebruikt voor de .apk's op GitHub; met Android Studio kun je ook gewoon de map android/ openen.
#
#   ./build.sh          bouwt build/waterstand.apk
#   ./build.sh test     draait alleen de tests van de logica op de pc (Java + test/fixtures)
#   ./build.sh aab      bouwt daarnaast build/waterstand.aab voor Google Play
#                       (nodig: BUNDLETOOL=/pad/naar/bundletool-all.jar, van github.com/google/bundletool)
#
# Nodig (Ubuntu/Debian):
#   sudo apt install openjdk-17-jdk android-sdk-build-tools dalvik-exchange apksigner zipalign
#   ANDROID_JAR=/pad/naar/android-36/android.jar   (uit de Android SDK: platforms/android-36)
#   RES_JAR=/pad/naar/android-33/android.jar       (alleen nodig als je aapt2 te oud is voor
#                                                  android-36; aapt2 29 uit Ubuntu leest t/m 33)
#
# Ondertekenen: zet KEYSTORE (en eventueel KEYSTORE_PASS, KEY_ALIAS). Zonder KEYSTORE wordt een
# eigen sleutel in build/ gemaakt. Een nieuwe sleutel betekent wel dat je de app eerst moet
# verwijderen voordat een nieuwe versie over een oude heen geïnstalleerd kan worden.
set -euo pipefail
cd "$(dirname "$0")"

VERSION_NAME="${VERSION_NAME:-2026.12.1}"
VERSION_CODE="${VERSION_CODE:-48}"
MIN_SDK=26
TARGET_SDK=36
SRC=app/src/main
OUT=build
JSON_JAR="${JSON_JAR:-$OUT/json.jar}"

host_test() {
  mkdir -p "$OUT/test"
  if [ ! -f "$JSON_JAR" ]; then
    # Maven Central weigert soms even (HTTP 403/429 op CI): opnieuw proberen, ook via de tweede host en de Google-spiegel
    local pad=org/json/json/20250517/json-20250517.jar
    curl -sfL --retry 4 --retry-delay 5 --retry-all-errors -o "$JSON_JAR" "https://repo.maven.apache.org/maven2/$pad" ||
      curl -sfL --retry 4 --retry-delay 5 --retry-all-errors -o "$JSON_JAR" "https://repo1.maven.org/maven2/$pad" ||
      curl -sfL --retry 4 --retry-delay 5 --retry-all-errors -o "$JSON_JAR" "https://maven-central.storage-download.googleapis.com/maven2/$pad"
  fi
  echo "3ea61b2a06e31edf1c91134fe9106b0ebb16628be169f3db75bc7a2b06b45796  $JSON_JAR" | shasum -a 256 -c - >/dev/null
  local J=$SRC/java/io/github/docnl/waterstand
  javac -nowarn -d "$OUT/test" -cp "$JSON_JAR" \
    $J/L.java $J/TaalEN.java $J/WaterData.java $J/Stations.java $J/Grenzen.java $J/Format.java $J/Astro.java $J/Rws.java $J/Pegel.java $J/Hic.java $J/Bsh.java $J/Extra.java $J/Wind.java $J/Cache.java $J/GetijKalender.java $J/GetijMaand.java test/HostTest.java test/LogicTest.java
  java -cp "$OUT/test:$JSON_JAR" io.github.docnl.waterstand.HostTest test/fixtures
  java -cp "$OUT/test:$JSON_JAR" io.github.docnl.waterstand.LogicTest
}

if [ "${1:-}" = "test" ]; then
  host_test
  exit 0
fi

: "${ANDROID_JAR:?Zet ANDROID_JAR naar platforms/android-$TARGET_SDK/android.jar}"
AAPT2="${AAPT2:-aapt2}"
DX="${DX:-dalvik-exchange}"
ZIPALIGN="${ZIPALIGN:-zipalign}"
APKSIGNER="${APKSIGNER:-apksigner}"

host_test

rm -rf "$OUT/res" "$OUT/gen" "$OUT/classes" "$OUT"/*.apk "$OUT/classes.dex"
mkdir -p "$OUT/res" "$OUT/gen" "$OUT/classes"

echo "== resources"
# Gradle haalt de pakketnaam uit app/build.gradle; aapt2 wil hem in het manifest.
sed 's#<manifest #<manifest package="io.github.docnl.waterstand" #' "$SRC/AndroidManifest.xml" > "$OUT/AndroidManifest.xml"
"$AAPT2" compile --dir "$SRC/res" -o "$OUT/res/res.zip"
"$AAPT2" link -I "${RES_JAR:-$ANDROID_JAR}" --manifest "$OUT/AndroidManifest.xml" \
  --min-sdk-version $MIN_SDK --target-sdk-version $TARGET_SDK \
  --version-code "$VERSION_CODE" --version-name "$VERSION_NAME" \
  --java "$OUT/gen" -o "$OUT/unsigned.apk" "$OUT/res/res.zip"

echo "== java"
if ! javac -nowarn -source 8 -target 8 -encoding UTF-8 -bootclasspath "$ANDROID_JAR" -d "$OUT/classes" \
  $(find "$SRC/java" "$OUT/gen" -name '*.java') > "$OUT/javac.log" 2>&1; then
  grep -v -e '^Picked up' "$OUT/javac.log"
  echo "Compileren mislukt"
  exit 1
fi
grep -v -e '^Picked up' -e 'bootstrap class path' -e 'source value 8' -e 'target value 8' -e '^warning: \[options\]' \
  -e 'To suppress warnings' -e '^[0-9]* warnings*$' -e '^Note:' "$OUT/javac.log" || true

echo "== dex"
"$DX" --dex --min-sdk-version=$MIN_SDK --output="$OUT/classes.dex" "$OUT/classes"
(cd "$OUT" && zip -q unsigned.apk classes.dex)

if [ "${1:-}" = "aab" ]; then
  echo "== app bundle"
  : "${BUNDLETOOL:?Zet BUNDLETOOL naar bundletool-all.jar}"
  rm -rf "$OUT/aab" "$OUT/waterstand.aab"
  mkdir -p "$OUT/aab/proto" "$OUT/aab/base/manifest" "$OUT/aab/base/dex"
  "$AAPT2" link --proto-format -I "${RES_JAR:-$ANDROID_JAR}" --manifest "$OUT/AndroidManifest.xml" \
    --min-sdk-version $MIN_SDK --target-sdk-version $TARGET_SDK \
    --version-code "$VERSION_CODE" --version-name "$VERSION_NAME" \
    -o "$OUT/aab/proto.apk" "$OUT/res/res.zip"
  (cd "$OUT/aab/proto" && unzip -q ../proto.apk)
  mv "$OUT/aab/proto/AndroidManifest.xml" "$OUT/aab/base/manifest/"
  mv "$OUT/aab/proto/resources.pb" "$OUT/aab/proto/res" "$OUT/aab/base/"
  cp "$OUT/classes.dex" "$OUT/aab/base/dex/"
  (cd "$OUT/aab/base" && zip -q -r ../base.zip .)
  java -jar "$BUNDLETOOL" build-bundle --modules="$OUT/aab/base.zip" --output="$OUT/waterstand.aab"
  if [ -n "${KEYSTORE:-}" ]; then
    jarsigner -keystore "$KEYSTORE" -storepass "${KEYSTORE_PASS:-waterstand}" \
      -sigalg SHA256withRSA -digestalg SHA-256 "$OUT/waterstand.aab" "${KEY_ALIAS:-waterstand}" >/dev/null
    jarsigner -verify "$OUT/waterstand.aab" | tail -1
  else
    echo "Let op: zonder KEYSTORE is de .aab niet ondertekend (Google Play wil hem ondertekend)."
  fi
  rm -rf "$OUT/aab"
  echo "Klaar: $OUT/waterstand.aab ($(du -h "$OUT/waterstand.aab" | cut -f1))"
fi

echo "== uitlijnen en ondertekenen"
"$ZIPALIGN" -f -p 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"
if [ -z "${KEYSTORE:-}" ]; then
  KEYSTORE="$OUT/eigen-sleutel.jks"
  KEYSTORE_PASS="${KEYSTORE_PASS:-waterstand}"
  if [ ! -f "$KEYSTORE" ]; then
    keytool -genkeypair -keystore "$KEYSTORE" -storepass "$KEYSTORE_PASS" -keypass "$KEYSTORE_PASS" \
      -alias waterstand -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=Waterstand" 2>/dev/null
  fi
fi
"$APKSIGNER" sign --ks "$KEYSTORE" --ks-pass "pass:${KEYSTORE_PASS:-waterstand}" \
  --ks-key-alias "${KEY_ALIAS:-waterstand}" --min-sdk-version $MIN_SDK \
  --out "$OUT/waterstand.apk" "$OUT/aligned.apk"
"$APKSIGNER" verify "$OUT/waterstand.apk"
rm -f "$OUT/unsigned.apk" "$OUT/aligned.apk"
echo "Klaar: $OUT/waterstand.apk ($(du -h "$OUT/waterstand.apk" | cut -f1))"
