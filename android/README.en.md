# Waterstand for Android

*[Back to the overview](../README.en.md) · [Nederlands](README.md)*

Android app with the current water level at the nearest Rijkswaterstaat gauging station, with a graph of the measured level, the forecast and the astronomical tide. The same features as the iOS app (except Siri and Audio Graphs) and the same design as the ESP32 displays. Version 5.0 (version code 41), Android 8.0 and later. What the app has beyond the displays is in the [feature table](../README.en.md#features-per-platform).

![Hoek van Holland](docs/scherm.png) ![Sun and moon](docs/zon_en_maan.png)

*Screenshots from an earlier version, in Dutch, with real Rijkswaterstaat data (Hoek van Holland, 2 December 2026). The app is also available in English.*

Made by Marc Elvery, with Claude (Claude Opus 5.5 and 5.6, Anthropic). Licence: [GPL-3.0](../LICENSE).

## Installing

The app is not public on Google Play yet: it is being tested through a test track first (see [PLAY.md](PLAY.md), in Dutch, with the English listing). Until then you build it yourself (see *Building it yourself*) and put the `.apk` on your phone:

1. Put the file on your phone (for example from your computer or a cloud folder) and tap it.
2. Android asks whether you want to allow apps from this source: switch that on for your file manager and go back.
3. Tap **Install**. Play Protect may warn that the app is unknown. That is right: it doesn't come from the Play Store. Choose **Install anyway**.
4. Open **Waterstand** and allow location (approximate is enough). Without location you choose a station yourself.

The app uses the internet and asks for your (approximate) location and, only if you switch on Threshold notification, permission for notifications. It never sends your location anywhere ([privacy](../PRIVACY.md#privacy-policy-english)). You install a new version the same way, signed with the same key; your settings are kept.

## What it does

- Picks the nearest station to your location, or a station you choose: from the list (by distance or name, with search) or on the map. By default the 170 stations with a forecast, an astronomical tide or at sea; with the **Stations with measurements only** switch all 323 (also on lakes, rivers and canals). At sea (12 platforms and measuring posts in the North Sea and Kralendijk on Bonaire) it is cm MSL.
- **Germany and Belgium** (switches under Countries): German stations from PEGELONLINE (cm gauge), with tide and forecast from the BSH on the coast; Belgian tide gauges from the HIC (cm TAW).
- Big number with trend (cm per hour), the forecast and the astronomical tide now, and the **surge**.
- Graph with the **measured level** (blue), **forecast** (coral red) and **astronomical tide** (grey, dotted). The future is to the right of the dotted line.
- Next **high water** and **low water** at tidal stations, with an **agger** (double low water) if there is one.
- **Moon** with illuminated percentage and spring/neap tide. Tap it for sun and moon rise/set, twilight, a tide clock and the tidal range for the next four weeks.
- **Tide calendar** (calendar button at the bottom): low and high water, tidal range, moon phases, and spring tide (S) and neap tide (N) for every day up to the end of 2027, with a day card and the tide curve of a day.
- **Water temperature**, **wind** at the station (Beaufort, direction, gusts) and **discharge** of the Rhine and Meuse below high and low water; each can be switched on or off.
- **Alarm** (Off / RWS / Own): by default the Rijkswaterstaat warning levels for the station (low, slightly raised, raised, high water, extreme). When the measurement or forecast reaches such a level, the area is coloured and the status line says when.
- **Threshold notification**: a push notification when the measurement or the forecast passes a level, at the moment itself or up to 3 hours in advance, even when the app is closed. There is no server: the app schedules the notifications itself and refreshes in the background now and then, so don't rely on it blindly.
- **Height above LAT** (ALAT, the chart datum) at 77 stations, also in the tide calendar and the widgets. Enter the chart depth and you see the real water depth. Accurate to about 30 cm.
- **Home screen widgets**: the number with high and low water, a small graph and a wide graph. Each widget has its own station and its own number of hours back and ahead; tap it to open the app at that station.
- **Current planner (test)** (boat at the bottom): when best to travel between Dordrecht and the Kil, going with the current. Choose depart or arrive by, your speed and the height of your boat (for the bridge). Current from RWSOS, wind from Open-Meteo. Still a test feature: always check for yourself.
- **Night mode** (Off / On / Auto): everything red and dimmed; Auto follows your phone's dark theme.
- **Dutch and English**; Auto follows your phone's language.
- **Accessibility**: TalkBack also reads out the graph, the text follows your phone's font size and the lines differ without colour too.
- **Information** (i button): manual and explanation of tides.
- If Rijkswaterstaat provides no astronomical tide for a tide station, it is taken from the nearest station within 15 km that does; this is shown below the legend.
- Refreshes every 5 minutes while the app is open; the latest data is kept, so the graph is there straight away when you open the app. Data older than 25 minutes is reported in yellow.
- In landscape the data is on the left and the graph on the right.

## Controls

- **Tap a moment** in the graph, or **drag with one finger**: the cursor line follows, and the big number and the legend belong to that time. Below the graph you see how far it reaches ("−12 h", "+1.5 days").
- **Two fingers**: pinch to zoom smoothly and move sideways together to pan (up to 48 hours back and ahead, 4 days on screen when fully zoomed out). **Double-tap**, or tap "↺ Now", to go back to now.
- **Swipe over the name or the number** for the next (to the left) or previous station by distance.
- **Long-press the graph** or the **gear**: settings (window up to 48 hours back and ahead, alarm and notification, LAT and chart depth, temperature, discharge and wind, countries, night mode, language, keep screen on, version, sources and "What's new").
- **Tap the status line, or long-press the name**: choose a station. **Automatic** always picks the nearest one.
- **Tap the name**: if a long name doesn't fit, it scrolls once.
- **Tap the moon**: sun and moon. **Tap the line with temperature, wind and discharge**: details.
- **Buttons at the bottom**: refresh, current planner, tide calendar, information and settings.

![Settings](docs/instellingen.png) ![Dordrecht, 12 hours back and ahead](docs/dordrecht.png)

![Landscape](docs/liggend.png)

## How it works

The app uses the same approach as the firmware and the iOS app, in Java, without libraries outside Android itself:

| File | What |
|---|---|
| `Rws.java` | Fetching from Rijkswaterstaat: the first time measurement, forecast and astronomical tide in one request, after that only the new part |
| `Pegel.java`, `Bsh.java`, `Hic.java` | German (PEGELONLINE, BSH) and Belgian (HIC) stations |
| `Extra.java` | Water temperature and discharge |
| `WaterData.java` | 10-minute grid, high and low water, agger, moon phase, spring tide, warning levels (same logic as `src/waterdata.cpp`) |
| `Astro.java`, `GetijMaand.java` | Rise, set and twilight; tidal range per day |
| `Stations.java`, `Grenzen.java` | Stations and warning levels (made with `tools/genereer_stations.py` and `tools/genereer_grenzen.py`) |
| `Cache.java` | Latest data per station |
| `MainActivity.java`, `ChartView.java`, `MoonView.java`, `TideClockView.java`, `RangeBarsView.java`, `StationMapView.java`, `InfoView.java` | Screens, with the same colours and layout as the displays and iOS |
| `WaterWidget.java`, `WidgetRender.java`, `WidgetConfigActivity.java` | The widgets |
| `Vaarplanner.java`, `PlannerScreen.java` | Current planner (test) |
| `GetijKalender.java`, `KalenderScreen.java` | Tide calendar: data per month and the screen |
| `Alat.java`, `AlatTabel.java` | Conversion from NAP to LAT per station and the water depth |
| `Melding.java` | Threshold notification: scheduling and refreshing in the background |
| `Wind.java` | Wind at the station (Open-Meteo) |
| `L.java`, `Taal.java`, `TaalEN.java` | Language choice and the English texts (`TaalEN.java` comes from `vertalingen/en.txt`) |
| `Theme.java`, `Sluitknop.java`, `Plek.java` | Colours and line styles, the close button, the last known place (kept out of the backup) |
| `Changelog.java` | "What's new": add to it for every version |

Which data each Dutch station has is in [docs/meetpunten.md](docs/meetpunten.md) (in Dutch, as of 4 December 2026).

## Building it yourself

### With Android Studio

Open the `android/` folder in Android Studio and click **Run**. Android Studio uses `app/build.gradle` and the Gradle wrapper. A debug build is signed with your own Android Studio's debug key; to install it over the release version you have to remove the app first.

### Without Android Studio (this is how the .apk and .aab are built)

`build.sh` builds the .apk with separate tools, without Gradle. On Ubuntu or Debian:

```sh
sudo apt install openjdk-17-jdk android-sdk-build-tools dalvik-exchange apksigner zipalign
ANDROID_JAR=~/Android/Sdk/platforms/android-36/android.jar ./build.sh
```

Ubuntu's `aapt2` (version 29) can't read `android-36/android.jar`; in that case also set `RES_JAR` to `platforms/android-33/android.jar`. Without `KEYSTORE` the script makes its own key in `build/`. You make an app bundle for Google Play with `./build.sh aab`; see [PLAY.md](PLAY.md).

### Tests

```sh
./build.sh test
```

This tests the logic on the PC with the same real Rijkswaterstaat responses as the firmware (`test/fixtures/`): high and low water with agger at Hoek van Holland, the low water with a flat bottom at Dordrecht, moon phase and sun and moon rise/set.

## Assumptions and limitations

- The app refreshes every 5 minutes while it is open. Widgets and notifications refresh in the background when Android allows it; with battery saver on that can be later.
- The app only asks for your approximate location. The distance to the station can therefore be a few kilometres off.

## Source

**Source: Rijkswaterstaat.** Measurements, forecasts, astronomical tide, water temperature, discharge and stations come from the Rijkswaterstaat Waterwebservices, the warning levels from [Waterinfo](https://waterinfo.rws.nl/), and the current forecast for the current planner from [RWSOS](https://rwsos.rws.nl/viewer/map/rmm/stroming). Rijkswaterstaat provides this data as open data, without an account or key; see [About water data](https://rijkswaterstaatdata.nl/onze-data/waterdata/) and [Open data at Rijkswaterstaat](https://www.rijkswaterstaat.nl/zakelijk/open-data) (both in Dutch). Germany: PEGELONLINE of the WSV (DL-DE Zero 2.0) and the BSH (CC BY 4.0). Belgium: Hydrological Information Centre of Flanders Hydraulics. Wind: [weather data by Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0). LAT: Netherlands Hydrographic Service. Map: © OpenStreetMap contributors. The same sources with links are at the bottom of the settings. More in [Sources](../README.en.md#sources).

Not affiliated with Rijkswaterstaat; for official information see Waterinfo. Licence: [GPL-3.0](../LICENSE).
