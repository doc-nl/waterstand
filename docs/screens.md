# Waterstand on an ESP32 display

*[Back to the overview](../README.en.md) · [Nederlands](schermen.md)*

Firmware for three Waveshare touch displays (round, wide and small) that show the current water level of the nearest Rijkswaterstaat station, with a chart of the measured level, the forecast and the astronomical tide. The display is an always-on water level clock: plug it into a USB charger and it refreshes itself.

The displays start in Dutch. For English, tap **English** below the list of Wi-Fi networks at the first start, or later in the settings under **Weergave** (Display). The screenshots below are in Dutch; this guide gives the Dutch words too.

![The round display with data from Hoek van Holland](scherm.png)

*Screenshot from the PC simulation with real data from Hoek van Holland. At the bottom there is an agger: a double low water.*

![The same on the wide 4.3 inch display](scherm_breed.png)

*On the wide display (800×480) the chart runs across the full width.*

![The same on the small 2.8 inch display](scherm_klein.png)

*On the small display (320×240, landscape) everything is more compact: HW and LW next to the number, the chart below it.*

## What it does

- Picks the nearest Rijkswaterstaat station to the location you set, or a station you choose on the display.
- Shows the latest measured water level in cm relative to NAP (the Dutch ordnance datum; at sea relative to mean sea level, cm MSL), with the time, the distance from your town to the station and how fast the water is rising or falling (cm per hour, "cm/u" on the display).
- Shows the forecast (*verwacht*) and the astronomical tide (*astro*), and the **surge** (*opzet*): how far the measurement is above (or below) the astronomical tide, for example because of wind.
- Draws a chart with three lines:
  - **measured** (blue, thick): measured water level
  - **forecast** (coral red): expected water level
  - **astronomical** (grey, dotted): astronomical tide
- Shows the next **high water** (HW) and **low water** (LW), with the day if that is not today. Orange letters come from the forecast, grey ones are the astronomical tide only. With an **agger** (a double low water, as at Hoek van Holland) the other low water of the pair is shown below it.
- Shows the **moon** with the illuminated percentage and **spring tide** (*springtij*) or **neap tide** (*doodtij*). Tap it for sun and moon rise/set, twilight and a tide clock.
- **Alarm** with the Rijkswaterstaat thresholds (or your own), **night mode**, and the **wind**, **water temperature** and **discharge** of the Rhine and Meuse.
- **Tide calendar** with high and low water, tidal range, spring tide and neap tide per day, and heights relative to **ALAT** (chart datum) at 77 stations.
- Texts in Dutch or English.
- The chart starts at 12 hours back and 12 hours ahead (adjustable from 1 to 24 hours each). With two fingers you zoom from 1 to 48 hours on screen; data is available for 48 hours back and 48 hours ahead.
- Fetches new data every 5 minutes (Rijkswaterstaat measures every 10 minutes). If the data is older than 25 minutes, the status line turns yellow and shows the time and the age.

What the displays do and don't have compared with the apps is in the [feature table](../README.en.md#features-per-platform).

## Hardware

You pick the board with the PlatformIO environment (see *Flashing*).

| | Round | Wide | Small |
|---|---|---|---|
| Board | [ESP32-S3-Touch-LCD-2.8C](https://www.waveshare.com/wiki/ESP32-S3-Touch-LCD-2.8C) | [ESP32-S3-Touch-LCD-4.3B](https://docs.waveshare.com/ESP32-S3-Touch-LCD-4.3B) | [ESP32-C5-Touch-LCD-2.8](https://docs.waveshare.com/ESP32-C5-Touch-LCD-2.8) |
| Chip | ESP32-S3 | ESP32-S3 | ESP32-C5 (RISC-V, Wi-Fi 2.4 and 5 GHz) |
| Display | round, 2.8 inch, 480×480, ST7701S | 4.3 inch, 800×480, ST7262 | 2.8 inch, 240×320, ST7789 (SPI), used in landscape as 320×240 |
| Touch | GT911 | GT911 | CST3530 |
| IO expander | TCA9554 | CH422G | CH32V003 |
| Brightness | dimmable (PWM) | backlight on/off only; dimming is done in software | dimmable (PWM) |
| Environment | `waveshare-2_8c` (default) | `waveshare-4_3b` | `waveshare-c5-2_8` |

All three have 8 MB PSRAM and at least 16 MB flash. Apart from that you only need a USB-C cable.

## Installation

### 1. Software

1. Install [Visual Studio Code](https://code.visualstudio.com/).
2. Install the **PlatformIO IDE** extension in it.
3. Download this project: `git clone https://github.com/doc-nl/waterstand.git` (or via *Code → Download ZIP* on GitHub).
4. Open the folder in VS Code. The first time, PlatformIO downloads the compiler, the Arduino framework (Arduino-ESP32 3.3 via [pioarduino](https://github.com/pioarduino/platform-espressif32)) and the libraries (LVGL 8.3 and ArduinoJson 7) by itself. This can take a few minutes.

### 2. Configuration (not needed)

You set the Wi-Fi and your town on the display itself after flashing; see *First start*. You don't have to change any code.

Want to fix something in the firmware? Copy `include/secrets.example.h` to `include/secrets.h` and remove the `//` from the lines you fill in: Wi-Fi (`WIFI_SSID`, `WIFI_PASSWORD`), an exact location (`LOCATION_LAT`, `LOCATION_LON`) or a fixed station (`STATION_CODE`, codes in [`include/stations.h`](../include/stations.h)). A display with an existing `secrets.h` keeps working after an update. What you choose on the display takes precedence over `secrets.h`.

Other settings, such as the time zone, brightness and the default window, are explained in [`include/config.h`](../include/config.h). You can override them by defining them in `secrets.h`.

`secrets.h` is in `.gitignore`, so your Wi-Fi password never ends up on GitHub.

### 3. Flashing

1. Connect the board with USB-C.
2. Pick the board: in the blue bar at the bottom of VS Code, click the environment (`env:waveshare-2_8c`) and choose `env:waveshare-4_3b` if you have the wide 4.3 inch display, or `env:waveshare-c5-2_8` for the small ESP32-C5 display.
3. Click **→ (Upload)** in the blue bar, or run `pio run -e waveshare-2_8c -t upload` (round), `pio run -e waveshare-4_3b -t upload` (wide) or `pio run -e waveshare-c5-2_8 -t upload` (small).
4. Upload fails? Hold the **BOOT** button, briefly press **RESET** and release BOOT. Then try again.
5. Is the picture upside down on the small display? Put `#define SCHERM_DRAAIING 3` in `secrets.h` and flash again (the default is 1).
6. The **Serial Monitor** (plug icon in the blue bar, 115200 baud) shows which station was picked and whether fetching works.

### 4. First start

Tap **English** below the list of networks for English; the display then restarts. The Dutch names are given below.

1. The display searches for Wi-Fi networks (*Wifi kiezen*). Tap yours and type the password (*Wachtwoord*). The round and wide versions only support 2.4 GHz. If your network is hidden, choose **Ander netwerk** (other network).
2. Choose your town (*Meetpunt kiezen*). Tap **Bepaal via wifi in de buurt** (use nearby Wi-Fi) and the display finds out where you are (see below). Or type the first letters of your station or town and tap it. **OK** shows the whole list. The display picks the nearest station and also uses the town for sun, moon and the automatic night mode.

![Typing the password](wifi.png) ![Choosing a town](plaats.png)

Both are remembered on the display. Moved house or a new router? Change your town in the settings under **Meetpunt** (station), with the button **Bij** (near) plus the name of your town at the top left. The settings also have a **Wifi** button. A new network is only saved once connecting has succeeded. Choosing another town sets the station back to automatic.

The Wi-Fi password is stored unencrypted in the board's memory, just as when you put it in the firmware. Erase the board before you give it away: `pio run -e waveshare-2_8c -t erase` (with the environment of your board).

The towns (almost 2,000 in the Netherlands, from about 500 inhabitants) are in [`include/plaatsenlijst.h`](../include/plaatsenlijst.h), made with `tools/genereer_plaatsen.py` from [GeoNames](https://www.geonames.org) (CC BY 4.0). Searching works without internet. You can also search for the name of a station.

**Bepaal via wifi in de buurt** uses [beaconDB](https://beacondb.net), a free service that knows where Wi-Fi networks are. Only when you tap the button does the display send the addresses (MAC) and signal strengths of the networks around you to beaconDB, without their names. Hidden networks and networks whose name ends in `_nomap` are left out. At least two networks are needed. If beaconDB doesn't know them, type your town. See [PRIVACY.md](../PRIVACY.md#privacy-policy-english).

## Controls

- **Drag one finger** over the chart: the cursor line follows, and the big number and the legend show the level at that time (in the colour of the line).
- **Two fingers**: pinch to zoom smoothly (1 to 48 hours on screen) and move them sideways together to pan. **Double-tap**, or tap the **Nu** (now) button, to go back to now. **Tap** the chart to move the line straight to that moment.
- **Swipe over the name or the number** for the next (to the left) or previous station by distance.
- **Tap the name**: if a long name doesn't fit, it scrolls once so you can see the rest.
- **Long-press the chart** or tap the **gear**: settings. There you choose the station, the number of hours back and ahead (1 to 24), the brightness, the night mode, the alarm, **Alle meetpunten** (all stations), **Weergave** (Display) and **Wifi**. **Uitleg** (explanation) covers the lines, the controls, the settings, the agger, the thresholds, the heights and the sources. Tap the **cross** at the top to save.
- **Choosing a station**: tap the station in the settings. The top left shows the town the distances are measured from; tap it to choose another. **Dichtbij** (nearby) and **A-Z** sort by distance or by name. The list shows 40 at a time; **Meer meetpunten** (more stations) shows the next page. Choose **Automatisch** (automatic) for the nearest one. The choice is remembered and takes precedence over `STATION_CODE`.
- **Tap the moon**: *Zon en maan* (sun and moon) with sunrise/sunset, civil and nautical twilight, moonrise/moonset, the moon phase and a tide clock. The hand points to the moon phase; blue is spring tide, grey is neap tide. The day comes from the real tidal range at the station. On the small display the moon is shown small next to the gear; tap it for everything.
- **Tide calendar** (*Getijkalender*): tap HW and LW, or the small calendar next to the gear (not on the small display). It shows four weeks from today, with low water on the left, high water on the right and the tidal range per day. **Spring tide** is the day with the largest range after new or full moon, **neap tide** the one with the smallest after a quarter moon. At the bottom you go to the next four weeks, as far as Rijkswaterstaat has calculated the tides. It is the astronomical tide, without wind and discharge.
- **Display** (*Weergave*, in the settings): switches for wind, water temperature and river discharge, height above ALAT, and the language (the display then restarts).
- **Height above ALAT**: all heights relative to chart datum, at the 77 stations for which that is known. Other stations stay in cm NAP. Your own threshold stays at the same height.
- **Wind**: "Wind SW 4 Bft, gusts 6", from an Open-Meteo weather model. Gusts are shown when they are at least 2 Beaufort stronger. Wind, water and an agger take turns if they don't fit together.
- **Water and discharge**: below high and low water there is a line such as "6,2 °C · Rijn 1.110↑ · Maas 230": the water temperature at the station and the discharge of the Rhine (Lobith) and the Meuse (Megen) in m³/s, with an arrow if it rises or falls by more than 5% in the next 24 hours. Tap the line for details about wind and water. Each can be turned off under **Weergave** (Display).
- **Night mode** (*Uit*, *Aan* or *Auto*: off, on or auto): everything turns red and dimmed, so the display doesn't dazzle you at night. Auto does this from sunset to sunrise at your location. A tap gives the normal colours for 30 seconds. The night brightness is set in `include/config.h`.
- **Alarm** (*Uit*, *RWS* or *Eigen*: off, Rijkswaterstaat or your own): **RWS** by default, the thresholds Rijkswaterstaat uses for the station on Waterinfo (low, slightly raised, raised, high water, extreme). You can also choose your own threshold in cm NAP. When the measurement or the forecast reaches one of these, a coloured dotted line appears in the chart, the area between the line and the threshold is shaded, and the status line says when, for example "Verlaagde waterstand om zo 18:20" (low water level at Sun 18:20). The thresholds are in `include/grenzen.h` and are generated with `tools/genereer_grenzen.py`.
- The dotted vertical line marks **now**. To the left you see what was measured, to the right (slightly lighter) the forecast.
- Without Wi-Fi, "Geen wifi, zie de instellingen" (no Wi-Fi, see the settings) appears after half a minute; the display keeps trying. For any other problem, a red message appears below the station name. The firmware tries again after a minute.

![The settings screen](instellingen.png) ![Sun and moon](maan.png)

On the wide display the settings are in two columns, without scrolling:

![Settings on the wide display](instellingen_breed.png)

The tide calendar and the display settings:

![Tide calendar](kalender.png) ![Display settings](weergave.png)

On the small display the settings scroll vertically, just like on the round display:

![Settings on the small display](instellingen_klein.png) ![Sun and moon on the small display](maan_klein.png)

*The screenshots come from the PC simulation (`test/host/run.sh`) and may differ in details from the latest firmware.*

## How it works

### Data source

The data comes from the public Rijkswaterstaat Waterwebservices (`ddapi20-waterwebservices.rijkswaterstaat.nl`); see [Sources](../README.en.md#sources). No account or API key is needed. The connection is encrypted (HTTPS) and the firmware checks the server certificate against a few fixed root certificates in [`include/rws_ca.h`](../include/rws_ca.h) (currently DigiCert Global Root G2), so nobody on your Wi-Fi can show fake water levels. If Rijkswaterstaat ever changes certificate issuer, regenerate the file with `python3 tools/genereer_rws_ca.py`.

The first time, the firmware fetches the measurement, forecast and astronomical tide in a single request (`ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen` without a process type, quantity `WATHTE` relative to `NAP` in compartment `OW`; at sea relative to `MSL`), for 48 hours back to 48 hours ahead. After that, each refresh only fetches the new part: the measurement from one hour before the last measurement and the forecast from three hours back. Every three hours it fetches everything again. One request is one encrypted connection, and setting that up is what takes the most time on the ESP32.

Water temperature and discharge also come from Rijkswaterstaat, every 15 minutes: the temperature from the nearest station that measures it (up to 40 km, list in `include/temperatuur.h`), and the discharge at Lobith and Megen with the forecast. The wind comes from [Open-Meteo](https://open-meteo.com/), for the station's coordinates.

The tide calendar uses the high and low water times that Rijkswaterstaat calculates itself (grouping `GETETBRKD2`, at sea `GETETBRKDMSL2`), 40 days per request. The page from today is fetched once a day, the others when you go to them.

### High and low water, agger and moon

High and low water are calculated from the Rijkswaterstaat forecast (or from the astronomical tide if there is no forecast). They are only shown at tidal stations. A high water is the highest point within two hours on either side, even if the peak is long and flat (Den Helder). The firmware looks for low waters in each period between two high waters. If such a period has two clear minimums, at most about 5 hours apart and with a rise of at least 5 cm between them, it is an agger. A ripple of a few centimetres just after low water does not count. A flat stretch while the water is falling (as at Dordrecht) does not count as a low water. Sun, moon and twilight are calculated from the date and the location; no internet is needed for that.

### Stations

The Rijkswaterstaat catalogue is several megabytes, too much for the ESP32. That is why a list of stations is kept in [`include/stations.h`](../include/stations.h): 323 stations where Rijkswaterstaat measures the water level, also on lakes, rivers and canals. 13 of them are at sea (12 platforms and measuring posts in the North Sea, and Kralendijk on Bonaire); they measure relative to mean sea level (MSL). For each station the list records whether it also provides a forecast and an astronomical tide.

- By default the firmware uses the 170 stations with a forecast, an astronomical tide or at sea, for the automatic choice and in the list.
- If you turn on **Alle meetpunten** (all stations) in the settings, the stations with only a measurement are also in the list (such as Nijkerk, Nuldernauw), marked "alleen meting" (measurement only). You then see the measured line, without high and low water. **Automatisch** only picks such a station if it is at least 5 km closer than the nearest station with a forecast.
- If a tide station temporarily provides no astronomical tide, it is taken from the nearest station within 15 km that does (not at sea: a platform doesn't borrow the tide from a neighbour).
- German and Belgian stations are only in the apps, not on the displays, on purpose.

The same list is in the Android and iOS apps; `tools/controleer_samenhang.py` checks this. To regenerate the header from the saved files in `tools/`:

```sh
python3 tools/genereer_stations.py
```

### Code

```
src/main.cpp          startup, Wi-Fi, time, fetch task
src/board.h           what the firmware uses from the board (display, touch, backlight)
src/board_2_8c.cpp    round 2.8C: ST7701S + RGB, IO expander TCA9554
src/board_4_3b.cpp    wide 4.3B: ST7262 RGB, IO expander CH422G
src/board_c5_2_8.cpp  small C5: ST7789 via SPI, touch CST3530, IO expander CH32V003
src/gt911.*           touch controller (round and wide)
src/rws.*             requests to Rijkswaterstaat
src/rws_parse.h       processing the JSON response
src/extra.*           wind, water temperature and discharge
src/wind.h            Open-Meteo response, Beaufort and wind direction
src/getij.*           tide calendar: tidal range, spring and neap tide
src/waterdata.*       time grid, high and low water, agger, thresholds, nearest station
src/astro.*           sun and moon rise/set, twilight, moon phase
src/ui.*              display with LVGL 8 (layouts for round, wide and small)
src/ui_instellen.*    choosing Wi-Fi and town on the display
src/ui_kalender.*     tide calendar on the display
src/taal.*            Dutch or English; taal_en.h is made from vertalingen/en.txt (tools/vertalingen.py)
src/netwerk.*         finding, connecting to and saving Wi-Fi networks
src/plaatsen.*        searching towns by name
src/plek.*            finding the location from nearby Wi-Fi (beaconDB)
src/fonts/            fonts (Montserrat), made with tools/genereer_fonts.sh
include/config.h      settings with default values
include/stations.h    generated list of stations
include/grenzen.h     generated thresholds per station
include/alat.h        generated list: NAP above ALAT per station
include/versie.h      version number, the same as the apps
include/temperatuur.h generated list of temperature stations
include/plaatsenlijst.h generated list of towns (GeoNames)
include/rws_ca.h      root certificates for the HTTPS connection
include/beacondb_ca.h root certificates for beaconDB
tools/                scripts for stations, towns, thresholds, certificates and fonts
test/                 PC tests and display simulation with real data
```

### Tests on the PC

You can test the logic and the display without a board. You need a C/C++ compiler, [LVGL 8.3.11](https://github.com/lvgl/lvgl/tree/v8.3.11) and [ArduinoJson 7](https://github.com/bblanchon/ArduinoJson):

```sh
LVGL_DIR=~/src/lvgl ARDUINOJSON_DIR=~/src/ArduinoJson test/host/run.sh
```

This also writes screenshots (`.ppm`) to `test/host/`, for the round display, (with prefix `breed_`) for the wide display and (with prefix `klein_`) for the small display; with `en_` in front for English. Only the logic (without LVGL, in a few seconds, with AddressSanitizer): `ARDUINOJSON_DIR=~/src/ArduinoJson test/host/run.sh logica`. An overview of all the project's tests is in the [README](../README.en.md#tests).

### Adding another board

Create `src/board_<name>.cpp` with the functions from `src/board.h`, add the display size in `board.h` and create an environment in `platformio.ini` that sets `-DBOARD_WAVESHARE_<NAME>`. The layout follows from the width and height: if the display is clearly wider than tall you get the wide layout, and if it is at most 400×300, the small one. You can use a portrait panel in landscape with `LCD_ROTATION` in `board.h`; LVGL then rotates the picture and touch along.

## Assumptions and limitations

- The pins and the display initialisation come from the Waveshare wiki and Waveshare's demo code (2.8C), from the board configuration of [ESP32_Display_Panel](https://github.com/esp-arduino-libs/ESP32_Display_Panel) (4.3B) and from [Waveshare's Arduino examples](https://github.com/waveshareteam/ESP32-C5-Touch-LCD-2.8) (C5).
- On the small display the picture is rotated in software (the panel is portrait), and with more than 22 hours on screen the chart shows one point per 20 minutes instead of per 10.
- On the 4.3B the backlight can only be on or off. Brightness and night mode are made there by darkening the colours; black then stays slightly lighter than on the round display.
- The window on the displays stays at 1 to 24 hours back and ahead (up to 48 in the apps), because zooming is slower on an ESP32.
- Only Dutch Rijkswaterstaat stations; no German or Belgian ones.
- The list of towns only has Dutch towns from about 500 inhabitants. If your village is not in it, choose a town nearby or search for the name of a station.
- Notifications, widgets, the map and the real water depth from the charted depth are only in the apps.
