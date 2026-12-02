# Waterstand ESP32

*[English below](#english)*

Firmware voor een rond ESP32-S3 touchscherm dat de actuele waterstand toont van het dichtstbijzijnde meetpunt van Rijkswaterstaat, met een grafiek van het verleden en de verwachting.

![Voorbeeld van het scherm met gegevens van Hoek van Holland](docs/scherm.png)

*Schermafdrukken uit de pc-simulatie met echte gegevens van Hoek van Holland (2 december 2026); de naam bovenaan schuift als hij te lang is.*

## Wat het doet

- Kiest het dichtstbijzijnde Rijkswaterstaat-meetpunt bij jouw locatie (of een meetpunt dat je zelf opgeeft).
- Toont de laatst gemeten waterstand in cm t.o.v. NAP, met tijdstip en een pijl voor stijgend of dalend.
- Tekent een grafiek met drie lijnen:
  - **meting** (blauw): gemeten waterstand
  - **verwachting** (oranje): voorspelde waterstand
  - **astronomisch** (paars): astronomisch getij
- Het venster is instelbaar: **1 tot 12 uur terug** en **1 tot 12 uur vooruit**. Tik op de knop onderaan het scherm. De keuze wordt onthouden.
- Haalt elke 5 minuten nieuwe gegevens op (Rijkswaterstaat meet elke 10 minuten).

## Hardware

| Onderdeel | Details |
|---|---|
| Board | [Waveshare ESP32-S3-Touch-LCD-2.8C](https://www.waveshare.com/wiki/ESP32-S3-Touch-LCD-2.8C) |
| Scherm | rond, 2,8 inch, 480×480, ST7701S, capacitieve touch (GT911) |
| Geheugen | 16 MB flash, 8 MB PSRAM |
| Verbinding | wifi 2,4 GHz |

Verder heb je alleen een USB-C-kabel nodig.

## Installatie

### 1. Software

1. Installeer [Visual Studio Code](https://code.visualstudio.com/).
2. Installeer daarin de extensie **PlatformIO IDE**.
3. Download dit project: `git clone https://github.com/doc-nl/waterstand-esp32.git` (of via *Code → Download ZIP* op GitHub).
4. Open de map in VS Code. PlatformIO downloadt de eerste keer zelf de compiler, het Arduino-framework en de bibliotheken (LVGL 8.3 en ArduinoJson 7). Dat kan een paar minuten duren.

### 2. Configuratie

Kopieer `include/secrets.example.h` naar `include/secrets.h` en vul in:

```c
#define WIFI_SSID     "jouw-netwerk"
#define WIFI_PASSWORD "jouw-wachtwoord"
#define LOCATION_LAT  52.0   // jouw breedtegraad
#define LOCATION_LON  4.3    // jouw lengtegraad
```

Je coördinaten vind je bijvoorbeeld in Google Maps: klik met rechts op je huis en klik op de getallen bovenaan het menu.

Wil je zelf een meetpunt kiezen? Zet dan ook `#define STATION_CODE "hoekvanholland"` in `secrets.h`. Alle codes staan in [`include/stations.h`](include/stations.h).

Andere instellingen, zoals tijdzone, helderheid en het standaardvenster, staan met uitleg in [`include/config.h`](include/config.h). Je kunt ze overschrijven door ze in `secrets.h` te definiëren.

`secrets.h` staat in `.gitignore`, dus je wifiwachtwoord komt nooit op GitHub.

### 3. Flashen

1. Sluit het board aan met USB-C.
2. Klik in de blauwe balk onderaan VS Code op **→ (Upload)**, of draai `pio run -t upload`.
3. Lukt uploaden niet? Houd de **BOOT**-knop ingedrukt, druk kort op **RESET** en laat BOOT los. Probeer dan opnieuw.
4. Via **Serial Monitor** (stekkertje in de blauwe balk, 115200 baud) zie je welk meetpunt gekozen is en of het ophalen lukt.

## Bediening

- **Knop onderaan** (`6 uur terug | 6 uur vooruit`): opent het instellingenscherm met twee schuifjes. Tik op **Klaar** om op te slaan.
- De verticale lijn **nu** markeert het huidige moment. Links daarvan zie je wat er gemeten is, rechts de verwachting.
- Bij een probleem verschijnt een rode melding onder de waterstand. De firmware probeert het na een minuut opnieuw.

## Hoe het werkt

### Databron

De gegevens komen uit de openbare [Waterwebservices van Rijkswaterstaat](https://rijkswaterstaatdata.nl/waterdata/) (`ddapi20-waterwebservices.rijkswaterstaat.nl`). Er is geen account of API-sleutel nodig. Per verversing doet de firmware drie aanvragen naar `ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen`, voor grootheid `WATHTE` (waterhoogte) t.o.v. `NAP` in compartiment `OW`, met procestype `meting`, `verwachting` en `astronomisch`. Het venster is altijd 12 uur terug tot 12 uur vooruit, zodat het wijzigen van de grafiek direct werkt zonder nieuwe download.

### Meetpunten

De catalogus van Rijkswaterstaat is enkele megabytes groot, te veel voor de ESP32. Daarom staat een lijst van meetpunten in [`include/stations.h`](include/stations.h). Die lijst bevat alleen meetpunten die alle drie de reeksen leveren (nu 61, langs de kust, in Zeeland, de Waddenzee en het benedenrivierengebied). De firmware kiest daaruit het punt dat hemelsbreed het dichtst bij je locatie ligt.

Lijst bijwerken:

```sh
python3 tools/genereer_stations.py
```

### Code

```
src/main.cpp         opstarten, wifi, tijd, ophaaltaak
src/board.*          scherm (ST7701S + RGB), touch (GT911), IO-expander (TCA9554)
src/rws.*            aanvragen bij Rijkswaterstaat
src/rws_parse.h      JSON-antwoord verwerken
src/waterdata.*      tijdraster, tijd parsen, dichtstbijzijnde meetpunt
src/ui.*             scherm met LVGL 8
include/config.h     instellingen met standaardwaarden
include/stations.h   gegenereerde lijst met meetpunten
tools/               script om de meetpuntenlijst te maken
test/                pc-tests en schermsimulatie met echte gegevens
```

### Tests op de pc

De logica (tijd, raster, meetpunt kiezen, JSON verwerken) en het scherm kun je zonder board testen. Je hebt een C/C++-compiler, [LVGL 8.3.11](https://github.com/lvgl/lvgl/tree/v8.3.11) en [ArduinoJson 7](https://github.com/bblanchon/ArduinoJson) nodig:

```sh
LVGL_DIR=~/src/lvgl ARDUINOJSON_DIR=~/src/ArduinoJson test/host/run.sh
```

Dit schrijft ook schermafdrukken (`.ppm`) naar `test/host/`.

## Aannames en beperkingen

- De pinnen en de initialisatie van het scherm komen uit de Waveshare wiki en de demo-code van Waveshare voor dit board.
- De verbinding met Rijkswaterstaat gebruikt HTTPS zonder certificaatcontrole. Het gaat om openbare data zonder inloggegevens, en zo blijft de firmware werken als Rijkswaterstaat van certificaat wisselt.
- Alle waarden zijn in cm t.o.v. NAP. Meetpunten zonder NAP-reeksen (bijvoorbeeld op meren) worden niet ondersteund.

## Licentie

[GPL-3.0](LICENSE): je mag het vrij gebruiken en aanpassen, zolang afgeleide versies ook onder GPL-3.0 open source blijven.

Dit project is niet verbonden aan Rijkswaterstaat of Waveshare.

---

## English

Firmware for a round ESP32-S3 touch display that shows the current water level of the nearest Rijkswaterstaat (Dutch water authority) gauge, with a graph of the measured level, the forecast and the astronomical tide. The window is adjustable from 1 to 12 hours back and 1 to 12 hours ahead via the touch screen.

**Hardware:** Waveshare ESP32-S3-Touch-LCD-2.8C (round, 480×480, ST7701S, GT911 touch).

**Quick start:**

1. Install VS Code with the PlatformIO IDE extension and open this folder.
2. Copy `include/secrets.example.h` to `include/secrets.h` and fill in your Wi-Fi and location (decimal degrees). Optionally set `STATION_CODE` to one of the codes in `include/stations.h`.
3. Connect the board and click Upload (`pio run -t upload`).

**Data:** the public Rijkswaterstaat Waterwebservices (`ddapi20-waterwebservices.rijkswaterstaat.nl`), no API key needed. The built-in station list contains the 61 gauges that provide measurement, forecast and astronomical tide relative to NAP; regenerate it with `python3 tools/genereer_stations.py`.

Not affiliated with Rijkswaterstaat or Waveshare. License: GPL-3.0.
