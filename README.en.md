# Waterstand

*[Nederlands](README.md) · English*

**The current water level at the nearest Rijkswaterstaat station, with a chart of the measured level, the forecast and the astronomical tide. For iPhone and iPad, for Android, and as an always-on water level clock on an ESP32 touch display.**

Rijkswaterstaat is the Dutch government agency for roads and waterways; it publishes all Dutch water level data as open data.

| ESP32 display | iPhone | Android |
|:---:|:---:|:---:|
| ![The round ESP32 display](docs/scherm.png) | ![The iPhone app](docs/iphone.png) | ![The Android app](android/docs/scherm.png) |
| round, wide or small Waveshare touch display | iOS 17 and later, also iPad | Android 8.0 and later |

All three show the same basics: the big number with how fast the water is rising or falling, the surge relative to the astronomical tide, the next high and low water (including the *agger*, the double low water), the moon with spring and neap tide, and an alarm with the Rijkswaterstaat thresholds. There is no account, no advertising and no tracking.

The apps and the displays are available in Dutch and English; the screenshots are in Dutch.

## Platforms

| | Where | Current version | How to get it |
|---|---|---|---|
| **ESP32 displays** | repository root (`src/`, `include/`, `platformio.ini`) | firmware on `main` | flash it yourself with VS Code and PlatformIO: [guide](docs/screens.md) |
| **iOS** (iPhone, iPad) | [`ios/`](ios/) | 2026.12.1 (build 42) | build it yourself with Xcode: [guide](ios/README.en.md). An [App Store listing](ios/appstore/listing.en.md) is being prepared. |
| **Android** | [`android/`](android/) | 2026.12.1 (version code 48) | build it yourself with Android Studio or `build.sh`: [guide](android/README.en.md). Google Play follows after a test period. |

### Supported displays

| | Round | Wide | Small |
|---|---|---|---|
| Board | [ESP32-S3-Touch-LCD-2.8C](https://www.waveshare.com/wiki/ESP32-S3-Touch-LCD-2.8C) | [ESP32-S3-Touch-LCD-4.3B](https://docs.waveshare.com/ESP32-S3-Touch-LCD-4.3B) | [ESP32-C5-Touch-LCD-2.8](https://docs.waveshare.com/ESP32-C5-Touch-LCD-2.8) |
| Display | round, 480×480 | 800×480 | 320×240 (landscape) |
| PlatformIO environment | `waveshare-2_8c` (default) | `waveshare-4_3b` | `waveshare-c5-2_8` |

## Features per platform

✓ = yes, – = no. The iOS and Android apps have the same features, except for Siri and Audio Graphs (the chart as sound, iOS); the displays are meant as a fixed clock on the wall or the desk and have slightly fewer.

| Feature | ESP32 displays | iOS | Android |
|---|:---:|:---:|:---:|
| **Water level and chart** | | | |
| Measured level, forecast and astronomical tide in one chart | ✓ | ✓ | ✓ |
| Big number with trend (cm per hour) and surge | ✓ | ✓ | ✓ |
| High and low water at tidal stations, with agger | ✓ | ✓ | ✓ |
| Drag the cursor with one finger, pinch and pan with two, double-tap = now | ✓ | ✓ | ✓ |
| Tap in the chart to put the cursor at that time | ✓ | ✓ | ✓ |
| Window at start (hours back and ahead) | 1 to 24 hours | 1 to 48 hours | 1 to 48 hours |
| Zoom out to | 48 hours on screen | 96 hours (4 days) | 96 hours (4 days) |
| Refreshes every 5 minutes | ✓ (always on) | ✓ (while the app is open) | ✓ (while the app is open) |
| Last data kept, chart shows immediately on opening | – | ✓ | ✓ |
| **Stations** | | | |
| Netherlands: 323 Rijkswaterstaat stations, 13 of them at sea (cm MSL) | ✓ | ✓ | ✓ |
| Stations with only a measurement behind a switch | ✓ | ✓ | ✓ |
| Nearest station picked automatically | ✓ (near the town you choose on the display) | ✓ (your device's location) | ✓ (your device's location) |
| Pick a station from a list | ✓ (by distance) | ✓ (distance or name, with search) | ✓ (distance or name, with search) |
| Pick a station on a map | – | ✓ | ✓ |
| Swipe to the next station | ✓ | ✓ | ✓ |
| Germany (PEGELONLINE and BSH) and Belgium (HIC) | – (on purpose) | ✓ | ✓ |
| **Extras** | | | |
| Alarm: Rijkswaterstaat thresholds or your own | ✓ | ✓ | ✓ |
| Notification at a threshold, at the moment itself or up to 3 hours ahead | – | ✓ | ✓ |
| Night mode (red and dimmed) | ✓ (Auto = sunset to sunrise) | ✓ (Auto = dark theme) | ✓ (Auto = dark theme) |
| Sun and moon: rise/set, twilight, moon phase, tide clock | ✓ | ✓ | ✓ |
| Tidal range for the next four weeks (bars) | – | ✓ | ✓ |
| Water temperature and discharge of the Rhine and Meuse | ✓ | ✓ | ✓ |
| Wind at the station (Beaufort, direction, gusts) | ✓ | ✓ | ✓ |
| Explanation of the tide and the controls | ✓ | ✓ | ✓ |
| Tide calendar: high and low water, spring and neap tide for a date of your choice (up to 2027) | ✓ (paged per four weeks) | ✓ | ✓ |
| Height relative to LAT (ALAT, nautical chart) at 77 stations, and real water depth from the chart depth | ✓ (without chart depth) | ✓ | ✓ |
| Set Wi-Fi and town on the display itself, without changing code | ✓ | n/a | n/a |
| Language: Dutch and English (Auto follows the device) | ✓ (choose on the display) | ✓ | ✓ |
| Home screen widgets, each with its own station and hours | – | ✓ | ✓ |
| Ask Siri (water level, high water, low water) | – | ✓ | – |
| Accessibility: spoken output (VoiceOver, TalkBack), control by name, larger text, lines that differ without colour | – | ✓ | ✓ |
| Keep screen on (as a fixed clock on the charger) | always on | ✓ | ✓ |
| "About this version": what the app does and what's new | – | ✓ | ✓ |
| Landscape and portrait | fixed layout per display | ✓ | ✓ |

## Quick start

- **ESP32 display**: open the folder in VS Code with PlatformIO, pick the board and click Upload. You then set the Wi-Fi and your town on the display itself. Everything is in [docs/screens.md](docs/screens.md).
- **iPhone or iPad**: open `ios/Waterstand.xcodeproj` in Xcode (16 or later) and press Run. With a free Apple ID you can also install it on your own iPhone. See [ios/README.en.md](ios/README.en.md).
- **Android**: open `android/` in Android Studio and click Run, or build without Android Studio using `android/build.sh`. See [android/README.en.md](android/README.en.md).

## Repository layout

```
src/, include/, platformio.ini   firmware for the ESP32 displays (PlatformIO, Arduino, LVGL 8)
docs/                            guide and screenshots of the displays
test/                            PC tests and display simulation, with real Rijkswaterstaat responses
tools/                           scripts: stations, thresholds, certificates, fonts, consistency
vertalingen/                     translations of the apps (en.txt), see tools/vertalingen.py
ios/                             iOS app (SwiftUI) with widgets and tests
android/                         Android app (Java, no libraries) with widgets and tests
.github/workflows/               tests and builds on GitHub for all three
PRIVACY.md                       privacy policy for the apps and the displays
```

The logic (10-minute grid, high and low water, agger, thresholds, moon) is the same on all three platforms, in C++, Swift and Java. The stations and thresholds are generated by scripts from the same files.

### Translations

All app texts are written in Dutch in the code and wrapped in `L("...")` (iOS) or `L.t("...")` (Android). The English texts are in [`vertalingen/en.txt`](vertalingen/en.txt): each Dutch line followed by a line starting with `= ` with the English text. `python3 tools/vertalingen.py` generates the tables for both apps and lists texts that are missing a translation. Adding another language means adding a file such as `vertalingen/de.txt` and one entry in `Taal.swift` and `L.java`.

## Tests

| What | How | Covers, among others |
|---|---|---|
| Firmware | `test/host/run.sh` | time, grid, Rijkswaterstaat JSON (also broken responses), HW/LW with agger (Hoek van Holland) and flat bottom (Dordrecht), thresholds and alarm, moon and sun, tide calendar, wind, translation, layout and touch on all three displays |
| Android | `cd android && ./build.sh test` | the same logic in Java |
| iOS | `cd ios && ./test.sh` and `swift test` (Mac with Xcode) | the same logic in Swift, and fetching with a simulated network |
| Consistency | `python3 tools/controleer_samenhang.py` | firmware, Android and iOS have the same stations, thresholds and test data, and only https addresses |

On GitHub these tests run automatically on every push (`.github/workflows/`): firmware tests and builds for all three displays, Android tests and build, and the iOS tests on a Mac (only when something in `ios/` changes).

## Sources

**Source: Rijkswaterstaat.** All Dutch water levels, forecasts, the astronomical tide, the stations, the water temperature, the discharge and the thresholds come from Rijkswaterstaat:

| What | Rijkswaterstaat service | Used in |
| --- | --- | --- |
| Measured level, forecast and astronomical tide, water temperature, discharge, list of stations | Waterwebservices (`ddapi20-waterwebservices.rijkswaterstaat.nl`) | displays, iOS, Android |
| Thresholds for the alarm (low, slightly raised, raised, high water, extreme) | [Waterinfo](https://waterinfo.rws.nl/) | displays, iOS, Android |

More about this data (in Dutch):

- [About water data](https://rijkswaterstaatdata.nl/onze-data/waterdata/) on the Rijkswaterstaat data portal: which water data exist, what they are used for and how to access them.
- [Open data at Rijkswaterstaat](https://www.rijkswaterstaat.nl/zakelijk/open-data): Rijkswaterstaat works on an "open, unless" basis; reuse of the data is allowed. No account or API key is needed.
- [Copyright](https://www.rijkswaterstaat.nl/copyright): the content of the Rijkswaterstaat website is covered by the Creative Commons zero declaration (CC0). Rijkswaterstaat asks for the attribution "Bron: Rijkswaterstaat" (Source: Rijkswaterstaat) on reuse, and that a derived work does not suggest that Rijkswaterstaat endorses it.

This project is not made or supported by Rijkswaterstaat. Values may differ or be missing; for official information see [Waterinfo](https://waterinfo.rws.nl/).

Other sources (in the apps, unless stated otherwise):

| What | Source | License |
| --- | --- | --- |
| German stations and water levels | [PEGELONLINE](https://www.pegelonline.wsv.de/) of the Wasserstraßen- und Schifffahrtsverwaltung des Bundes (WSV) | [DL-DE Zero 2.0](https://www.govdata.de/dl-de/zero-2-0) |
| Astronomical tide and forecast on the German coast | [BSH](https://www.bsh.de/) (Bundesamt für Seeschifffahrt und Hydrographie) | CC BY 4.0 |
| Belgian tide stations (cm TAW) | [Hydrological Information Centre](https://www.waterinfo.vlaanderen.be/) of Flanders Hydraulics | under the HIC's terms; automated use without a token is limited |
| Wind at the station | [weather data by Open-Meteo.com](https://open-meteo.com/) | [CC BY 4.0](https://open-meteo.com/en/licence) |
| Place names (displays only) | [GeoNames](https://www.geonames.org/) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| Finding your location from nearby Wi-Fi (displays only, on request) | [beaconDB](https://beacondb.net/) | see [privacy](https://beacondb.net/privacy) |
| Map (Android) | © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors | ODbL |
| Map (iOS) | Apple Maps (MapKit) | Apple's terms |

The apps show these attributions with links at the bottom of the settings and where the data is used. Sun and moon are calculated from the date and the location. The conversion from NAP to LAT comes from the Netherlands Hydrographic Service. Font on the displays: Montserrat (SIL Open Font License).

## Privacy

No personal data is collected. Your location stays on your device and is only used to pick the nearest station. On the displays, your town and Wi-Fi details stay on the display itself. The wind comes from Open-Meteo, for the station's coordinates. Only if you let a display find your location from Wi-Fi are the addresses of nearby networks sent to beaconDB. See [PRIVACY.md](PRIVACY.md#privacy-policy-english).

## Author and license

Made by **Marc Elvery**, with Claude (Claude Opus 5.5 and 5.6, Anthropic).

[GPL-3.0](LICENSE): you are free to use and modify it, as long as derived versions also remain open source under GPL-3.0. Questions or ideas? Open an [issue](https://github.com/doc-nl/waterstand/issues).

This project is not affiliated with Rijkswaterstaat, Waveshare, Apple or Google.
