# Waterstand for iPhone and iPad

*[Back to the overview](../README.en.md) · [Nederlands](README.md)*

The water level at the nearest Rijkswaterstaat gauging station, with a graph of the measured level, the forecast
and the astronomical tide. The same features as the Android app (`android/`) and the same design as the ESP32
displays, in Swift and SwiftUI. Version 4.3 (build 34), iOS 17 and later, for iPhone and iPad. What the app has
beyond the displays is in the [feature table](../README.en.md#features-per-platform).

![The app with Hoek van Holland](../docs/iphone.png) ![Sun and moon](../docs/iphone_maan.png)

*The screenshots are in Dutch; the app is also available in English.*

Made by Marc Elvery, with Claude (Claude Opus 5.5 and 5.6, Anthropic). Free software under the GPL-3.0 licence.
Source: Rijkswaterstaat (Waterwebservices, Waterinfo and, for the current planner, RWSOS), open data without an
account or key; see [About water data](https://rijkswaterstaatdata.nl/onze-data/waterdata/) (Dutch). Germany: PEGELONLINE
(DL-DE Zero 2.0) and BSH (CC BY 4.0); Belgium: HIC. LAT: Netherlands Hydrographic Service. Wind at the station and in
the current planner: [weather data by Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0). More in
[Sources](../README.en.md#sources).

The app is not in the App Store yet ([draft listing](appstore/listing.en.md)); you build it yourself with Xcode (see below).

## What the app does

**Main screen**

- Picks the nearest station automatically (location only "while using the app"), or a fixed station from the
  list (by distance or name, with search) or on the map. 170 stations with a forecast, a tide or at sea; 323 with the
  "Stations with measurements only" switch. At sea (12 platforms and measuring posts in the North Sea, and Kralendijk on Bonaire)
  in cm MSL.
- Big number with trend (cm per hour), legend with forecast, astronomical tide and surge.
- Graph: tap a moment or drag the cursor line with one finger; the big number and the legend then follow the cursor, in
  the colour of the line. Pinch and pan with two fingers (up to 48 hours back and ahead, 4 days on screen when fully
  zoomed out). Double-tap or the "↺ Now" button takes you back. Long press = settings.
- High and low water with agger (the double low water; only at tidal stations), moon with spring/neap tide.
- Below high and low water: the water temperature, the wind at the station (Beaufort, direction, gusts) and the discharge of the
  Rhine and Meuse; each can be switched on or off. Tap for details.
- Swipe over the name or number = next station. Long name: tap it and it scrolls once.
- The latest data for each station is kept, so the graph is there straight away when you open the app or swipe, even without
  internet. Old data gets a yellow line with its date and age.

**Calendar, sun and moon**

- Tide calendar (calendar button at the bottom): low and high water, tidal range, moon phases, and spring tide (S) and neap tide (N) for
  every day up to the end of 2027, with a day card and the tide curve of a day.
- Sun and moon (tap the moon): rise and set, civil and nautical twilight, tide clock and the tidal range for the
  next four weeks.

**Alarm and notifications**

- Alarm (Off / RWS / Own): the Rijkswaterstaat warning levels or your own level. Beyond a level the area between
  line and level is coloured, and the status line says when.
- Threshold notification: a push notification when the measurement or the forecast passes a level, at the moment itself or up to
  3 hours in advance, even when the app is closed. There is no server: the app schedules the notifications itself and refreshes in the
  background now and then. So don't rely on it blindly.

**On the water**

- Height above LAT (ALAT, the chart datum) at 77 stations, also in the tide calendar and the widgets. Enter the chart
  depth and you see the real water depth. Accurate to about 30 cm.
- Current planner (test, boat at the bottom): when to leave between Dordrecht and the Kil, with the RWSOS current
  forecast and wind from Open-Meteo. Still a test feature: always check for yourself.

**Outside the app**

- Home Screen widgets: small with the water level, small with a little graph, and wide with a graph and high and low
  water. Each widget has its own station and its own number of hours back and ahead.
- Siri: "What is the water level in Waterstand", "When is high tide in Waterstand" and the same for low tide. Or make your own
  phrase in the Shortcuts app.

**Belgium and Germany** (switch them on under Countries in the settings)

- German stations (PEGELONLINE of the WSV): level on the gauge board (cm gauge); forecast at over 40 stations on the Rhine,
  Elbe, Oder and Danube. On the North Sea coast and along the Elbe, Weser and Ems, astronomical tide and forecast from the
  BSH. Nothing is fetched for a country that is switched off.
- Belgian tide gauges (HIC, Flanders Hydraulics): 27 stations on the coast and the Zeeschelde with measurement, forecast
  and astronomical tide in cm TAW. The HIC only allows limited automated use without a token; a public
  release needs one.

**Display and explanation**

- Dutch and English (Auto follows your phone's language).
- Night mode (Off / On / Auto), keep screen on, portrait and landscape.
- Accessibility: VoiceOver also reads out the graph (with Audio Graphs), Voice Control works by name, the text follows Text Size (limited
  on some screens), Reduce Motion is respected and the lines differ without colour too.
- Information page (i button at the bottom) with a manual and an explanation of tides.
- Settings with version, maker, licence, sources (with links) and "What's new".

## Building and running in the simulator

You need a Mac with Xcode 16 or later. The simulator doesn't need an Apple Developer account.

1. Open `ios/Waterstand.xcodeproj` in Xcode.
2. Choose a simulator at the top (for example iPhone 16) and press ▶︎ (Run).
3. Allow location. A simulator is in Cupertino by default; in the simulator choose
   *Features → Location → Custom Location…* and enter for example 51.81 / 4.67 (Dordrecht).

Or from the command line:

```sh
cd ios
xcodebuild -project Waterstand.xcodeproj -scheme Waterstand \
  -destination 'platform=iOS Simulator,name=iPhone 16' -derivedDataPath build build
xcrun simctl boot "iPhone 16"; open -a Simulator
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Waterstand.app
xcrun simctl location booted set 51.81,4.67
xcrun simctl launch booted io.github.docnl.waterstand
```

You can also put it on your own iPhone with a free Apple ID: in Xcode choose your own team under *Signing &
Capabilities*. The app then works for 7 days; after that, install it again from Xcode.

## Unit tests

The logic (grid, fetching from Rijkswaterstaat, cache, temperature and discharge, stations, current planner) has unit
tests that run on the Mac, without a simulator and without internet (the network is simulated):

```sh
cd ios
swift test
```

Or open `ios/Package.swift` in Xcode and press ⌘U. The package only recompiles the files without SwiftUI/UIKit; the Xcode
project itself stays unchanged. Add a new screen file to `exclude` in `Package.swift`. The tests are in
`ios/WaterstandTests/` and use the same fixtures as the firmware (`test/fixtures/` in the repository root).

To measure speed in the simulator: the app logs every refresh ("3 verzoeken, 410 kB, 501 ms" and "extra: 244 ms";
*verzoeken* = requests):

```sh
xcrun simctl spawn booted log stream --level info --predicate 'subsystem == "io.github.docnl.waterstand"'
```

There is also a quick separate test set that runs on GitHub too (without SwiftPM):

```sh
cd ios && ./test.sh
```

It compiles the logic (everything without SwiftUI/UIKit) together with `Tests/main.swift` and tests it with the same real Rijkswaterstaat
responses as the firmware and the Android app, plus the rules of the current planner. No simulator is needed. New logic files (without
SwiftUI/UIKit) are included automatically.

## Structure

| File | What |
|---|---|
| `WaterData.swift` | 10-minute grid, high and low water, agger, warning levels, moon (same logic as `WaterData.java` and the firmware) |
| `Rws.swift` | Fetching from Rijkswaterstaat (three series at once; only the new part when refreshing), replacing missing series with a neighbour within 15 km |
| `Pegel.swift` | German stations and water levels via PEGELONLINE (list at most once a week, series put on the 10-minute grid) |
| `Hic.swift` | Belgian tide gauges via the HIC (measurement, forecast and astronomical tide in one request, cm TAW) |
| `Bsh.swift` | Astronomical tide and coastal forecast for German stations from the BSH (CC BY 4.0) |
| `StationMapView.swift` | Map for choosing a station (MapKit, pins clustered when zoomed out) |
| `Cache.swift` | Latest data per station on disk, so the graph is there straight away when starting and swiping |
| `Stations.swift` | The stations (generated, don't edit by hand) |
| `AppModel.swift` | State, location, refreshing every 5 minutes, settings, graph window |
| `ChartView.swift` | The graph and the gestures |
| `ContentView.swift` | Main screen (portrait and landscape) |
| `SettingsView.swift`, `StationPickerView.swift`, `MoonScreen.swift` | Settings, choosing a station, sun and moon (with twilight and tidal range) |
| `Astro.swift`, `GetijMaand.swift` | Rise, set and twilight; tidal range per day and spring/neap tide from a month of astronomical tide |
| `Changelog.swift` | "What's new": add to it for every version |
| `Extra.swift`, `ExtraView.swift`, `TempStations.swift` | Water temperature and discharge from Rijkswaterstaat |
| `InfoView.swift` | Information page with the manual and explanation of tides |
| `GetijKalender.swift`, `GetijKalenderView.swift` | Tide calendar: data per month and the screen |
| `Alat.swift`, `Alat+Model.swift`, `AppModel+Alat.swift` | Conversion from NAP to LAT per station (`Alat.swift` comes from `tools/genereer_alat.py`) and the water depth |
| `Melding.swift`, `Meldingen.swift`, `AppModel+Melding.swift` | Threshold notification: when, scheduling and refreshing in the background |
| `Wind.swift` | Wind at the station (Open-Meteo) |
| `Spraak.swift` | Questions to Siri (App Intents) |
| `Taal.swift`, `Taal+EN.swift` | Language choice and the English texts (generated from `vertalingen/en.txt`) |
| `Toegankelijkheid.swift`, `Sluitknop.swift`, `Plek.swift` | Text size and spoken output, the close button, the last known place (kept out of the backup) |
| `Vaarplanner.swift`, `VaarplannerData.swift`, `VaarplannerView.swift` | Current planner (test): model, data (RWSOS, Rijkswaterstaat, Open-Meteo) and screen |
| `ios/WaterstandWidget/` (separate folder) | The widgets (WidgetKit) |

The station list comes from the Android app:

```sh
python3 ios/tools/genereer_stations.py   # reads android/.../Stations.java
python3 ios/tools/maak_icoon.py          # app icon (same drawing as on Android)
```

New version: raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in the project and add to `Changelog.swift`. New
feature: also update `InfoView.swift`, `vertalingen/en.txt` (then run `python3 tools/vertalingen.py`), the READMEs and the
[App Store listing](appstore/listing.en.md) in both languages.
