# Waterstand ESP32

*[English below](#english)*

Firmware voor een ESP32 touchscherm van Waveshare (rond, breed of klein) dat de actuele waterstand toont van het dichtstbijzijnde meetpunt van Rijkswaterstaat, met een grafiek van het verleden en de verwachting.

![Voorbeeld van het scherm met gegevens van Hoek van Holland](docs/scherm.png)

*Schermafdruk uit de pc-simulatie met echte gegevens van Hoek van Holland (2 december 2026). Onderaan staat een agger: een dubbel laagwater.*

![Hetzelfde op het brede 4,3 inch scherm](docs/scherm_breed.png)

*Op het brede scherm (800×480) loopt de grafiek over de hele breedte.*

![Hetzelfde op het kleine 2,8 inch scherm](docs/scherm_klein.png)

*Op het kleine scherm (320×240, liggend) staat alles compacter: HW en LW naast het getal, de grafiek eronder. De agger staat als "agger · 1e was 14:30" onder het laagwater.*

## Wat het doet

- Kiest het dichtstbijzijnde Rijkswaterstaat-meetpunt bij jouw locatie, of een meetpunt dat je op het scherm kiest.
- Toont de laatst gemeten waterstand in cm t.o.v. NAP, met tijdstip, afstand tot het meetpunt en hoe snel het water stijgt of daalt (cm per uur).
- Toont de verwachting en het astronomisch getij van nu, en de **opzet**: hoeveel de meting boven (of onder) het astronomisch getij ligt, bijvoorbeeld door wind.
- Tekent een grafiek met drie lijnen:
  - **meting** (blauw, dik): gemeten waterstand
  - **verwachting** (koraalrood): voorspelde waterstand
  - **astronomisch** (grijs, gestippeld): astronomisch getij
- Toont het eerstvolgende **hoogwater** en **laagwater**. Bij een **agger** (dubbel laagwater, zoals bij Hoek van Holland) staat daaronder het andere laagwater van het paar.
- Toont de **stand van de maan** met het verlichte percentage. Bij volle en nieuwe maan is het getijverschil het grootst (springtij).
- Het venster is instelbaar: **1 tot 24 uur terug** en **1 tot 24 uur vooruit**. De keuze wordt onthouden.
- Haalt elke 5 minuten nieuwe gegevens op (Rijkswaterstaat meet elke 10 minuten). Zijn de gegevens ouder dan 25 minuten, dan wordt de statusregel geel.

## Hardware

De firmware werkt op drie boards van Waveshare. Je kiest het board met de PlatformIO-environment (zie *Flashen*).

| | Rond | Breed | Klein |
|---|---|---|---|
| Board | [ESP32-S3-Touch-LCD-2.8C](https://www.waveshare.com/wiki/ESP32-S3-Touch-LCD-2.8C) | [ESP32-S3-Touch-LCD-4.3B](https://docs.waveshare.com/ESP32-S3-Touch-LCD-4.3B) | [ESP32-C5-Touch-LCD-2.8](https://docs.waveshare.com/ESP32-C5-Touch-LCD-2.8) |
| Chip | ESP32-S3 | ESP32-S3 | ESP32-C5 (RISC-V, wifi 2,4 en 5 GHz) |
| Scherm | rond, 2,8 inch, 480×480, ST7701S | 4,3 inch, 800×480, ST7262 | 2,8 inch, 240×320, ST7789 (SPI), liggend gebruikt als 320×240 |
| Touch | GT911 | GT911 | CST3530 |
| IO-expander | TCA9554 | CH422G | CH32V003 |
| Helderheid | dimbaar (PWM) | verlichting alleen aan/uit; dimmen gebeurt in software | dimbaar (PWM) |
| Environment | `waveshare-2_8c` (standaard) | `waveshare-4_3b` | `waveshare-c5-2_8` |

Alle drie hebben 8 MB PSRAM en minstens 16 MB flash. Verder heb je alleen een USB-C-kabel nodig.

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
2. Kies het board: klik in de blauwe balk onderaan VS Code op de environment (`env:waveshare-2_8c`) en kies `env:waveshare-4_3b` als je het brede 4,3 inch scherm hebt, of `env:waveshare-c5-2_8` voor het kleine ESP32-C5-scherm.
3. Klik in de blauwe balk op **→ (Upload)**, of draai `pio run -e waveshare-2_8c -t upload` (rond), `pio run -e waveshare-4_3b -t upload` (breed) of `pio run -e waveshare-c5-2_8 -t upload` (klein).
4. Lukt uploaden niet? Houd de **BOOT**-knop ingedrukt, druk kort op **RESET** en laat BOOT los. Probeer dan opnieuw.
5. Staat het beeld op het kleine scherm ondersteboven? Zet dan `#define SCHERM_DRAAIING 3` in `secrets.h` en flash opnieuw (standaard is 1).
6. Via **Serial Monitor** (stekkertje in de blauwe balk, 115200 baud) zie je welk meetpunt gekozen is en of het ophalen lukt.

## Bediening

- **Kort tikken op de grafiek**: wisselt tussen 3, 6, 12 en 24 uur terug en vooruit. Het nieuwe venster staat even in de statusregel.
- **Lang drukken op de grafiek** of tikken op het **tandwiel** (onderaan, op het brede en kleine scherm rechtsboven): opent de instellingen. Daar stel je met − en + zelf het aantal uren terug en vooruit in (1 tot 24), en de helderheid van het scherm. Tik op **Klaar** om op te slaan.
- **Meetpunt kiezen**: tik in de instellingen op het meetpunt. Je krijgt een lijst van alle meetpunten, gesorteerd op afstand tot je locatie. Kies **Automatisch** voor het dichtstbijzijnde. De keuze wordt onthouden en gaat voor op `STATION_CODE`.
- **Tik op de maan**: opent *Zon en maan* met zon op/onder, maan op/onder, de maanfase en een getijklok. De wijzer staat op de maanfase; blauw is springtij (1 tot 4 dagen na nieuwe en volle maan), grijs is doodtij (1 tot 4 dagen na een kwartier). Onder de maan op het hoofdscherm staat "springtij" of "doodtij" als het zover is. Op het kleine scherm staat de maan klein naast het tandwiel, zonder tekst; tik erop voor alles.
- **Nachtmodus** (in de instellingen: Uit, Aan of Auto): alles wordt rood en gedimd, zodat het scherm je ogen 's nachts niet verblindt. Auto doet dat van zonsondergang tot zonsopgang op je locatie (`LOCATION_LAT`/`LOCATION_LON`). Een tik geeft 30 seconden de gewone kleuren. De nachthelderheid staat in `include/config.h`.
- **Alarm** (in de instellingen): standaard **RWS**, de grenswaarden die Rijkswaterstaat op Waterinfo voor het meetpunt gebruikt (licht verhoogd, verhoogd, hoogwater, extreem hoogwater). Je kunt ook een eigen niveau in cm NAP kiezen, of het alarm uitzetten. Je ziet er niets van tot de meting of de verwachting zo'n grens haalt. Dan verschijnt een gekleurde stippellijn in de grafiek (geel, oranje of rood), kleurt de lijn erboven mee en staat in de statusregel wanneer het water erboven komt en hoe hoog het wordt. De grenzen staan in `include/grenzen.h` en worden gemaakt met `tools/genereer_grenzen.py`.
- De gestippelde verticale lijn markeert **nu**. Links daarvan zie je wat er gemeten is, rechts (iets lichter) de verwachting.
- Bij een probleem verschijnt een rode melding onder de naam van het meetpunt. De firmware probeert het na een minuut opnieuw.

![Het instellingenscherm](docs/instellingen.png) ![Zon en maan](docs/maan.png)

Op het brede scherm staan de instellingen in twee kolommen, zonder schuiven:

![Instellingen op het brede scherm](docs/instellingen_breed.png)

Op het kleine scherm schuiven de instellingen verticaal, net als op het ronde scherm:

![Instellingen op het kleine scherm](docs/instellingen_klein.png) ![Zon en maan op het kleine scherm](docs/maan_klein.png)

## Hoe het werkt

### Databron

De gegevens komen uit de openbare Waterwebservices van Rijkswaterstaat (`ddapi20-waterwebservices.rijkswaterstaat.nl`); zie [Bronnen](#bronnen) voor de uitleg van Rijkswaterstaat en de voorwaarden. Er is geen account of API-sleutel nodig. De verbinding is versleuteld (HTTPS) en de firmware controleert het certificaat van de server tegen een paar vaste rootcertificaten in [`include/rws_ca.h`](include/rws_ca.h) (nu DigiCert Global Root G2), zodat niemand op je wifi valse waterstanden kan tonen. Verandert Rijkswaterstaat ooit van certificaatuitgever, maak het bestand dan opnieuw met `python3 tools/genereer_rws_ca.py`.

De eerste keer haalt de firmware meting, verwachting en astronomisch getij in één aanvraag op (`ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen` zonder procestype, grootheid `WATHTE` t.o.v. `NAP` in compartiment `OW`; op zee t.o.v. `MSL`), voor 48 uur terug tot 48 uur vooruit. Daarna haalt hij bij elke verversing alleen het nieuwe stuk op: de meting vanaf een uur voor de laatste meting en de verwachting vanaf drie uur terug. Elke drie uur weer alles. Eén aanvraag is één versleutelde verbinding, en juist het opzetten daarvan kost op de ESP32 de meeste tijd.

### Hoog- en laagwater, agger en maan

Hoog- en laagwater worden berekend uit de verwachting van Rijkswaterstaat (of uit het astronomisch getij als er geen verwachting is). Een hoogwater is het hoogste punt binnen twee uur aan beide kanten. Laagwaters zoekt de firmware per periode tussen twee hoogwaters. Liggen er in zo'n periode twee duidelijke dieptepunten met een opleving van minstens 5 cm ertussen, dan is het een agger. De maanfase wordt berekend uit de datum; daar is geen internet voor nodig.

### Meetpunten

De catalogus van Rijkswaterstaat is enkele megabytes groot, te veel voor de ESP32. Daarom staat een lijst van meetpunten in [`include/stations.h`](include/stations.h): alle 307 meetpunten waar Rijkswaterstaat de waterhoogte t.o.v. NAP meet, ook op meren, rivieren en kanalen. Per meetpunt staat erbij of het ook een verwachting en een astronomisch getij levert.

- Standaard gebruikt de firmware alleen de 155 meetpunten met een verwachting of getij, voor de automatische keuze en in de keuzelijst.
- Zet je in de instellingen **Alle meetpunten** aan, dan staan ook de meetpunten met alleen een meting in de lijst (zoals Nijkerk, Nuldernauw), met "alleen meting" eronder. Je ziet dan de gemeten lijn, zonder hoog- en laagwater. **Automatisch** neemt zo'n meetpunt alleen als het minstens 5 km dichterbij ligt dan het dichtstbijzijnde meetpunt met verwachting.
- De lijst toont 40 meetpunten per keer, de dichtstbijzijnde eerst; met **Meer meetpunten** en **Vorige meetpunten** blader je verder. Een gekozen meetpunt dat verder weg ligt staat bovenaan.
- Levert een getijstation even geen astronomisch getij (zoals nu bij IJmuiden, noordersluis, west), dan komt dat van het dichtstbijzijnde meetpunt binnen 15 km dat het wel heeft.

De lijst komt uit de bewaarde bestanden in `tools/` (wie er op 4 december 2026 echt een meting had, en welke reeksen erbij geleverd werden). Header opnieuw maken:

```sh
python3 tools/genereer_stations.py
```

### Code

```
src/main.cpp         opstarten, wifi, tijd, ophaaltaak
src/board.h          wat de firmware van het board gebruikt (scherm, touch, verlichting)
src/board_2_8c.cpp   rond 2.8C: ST7701S + RGB, IO-expander TCA9554
src/board_4_3b.cpp   breed 4.3B: ST7262 RGB, IO-expander CH422G
src/board_c5_2_8.cpp klein C5: ST7789 via SPI, touch CST3530, IO-expander CH32V003
src/gt911.*          touchcontroller (rond en breed)
src/rws.*            aanvragen bij Rijkswaterstaat
src/rws_parse.h      JSON-antwoord verwerken
src/waterdata.*      tijdraster, tijd parsen, dichtstbijzijnde meetpunt
src/astro.*          zon en maan op/onder, naam van de maanfase
src/ui.*             scherm met LVGL 8 (opmaak voor rond, breed en klein)
src/fonts/           lettertypen (Montserrat), gemaakt met tools/genereer_fonts.sh
include/config.h     instellingen met standaardwaarden
include/stations.h   gegenereerde lijst met meetpunten
tools/               scripts voor de meetpuntenlijst en de lettertypen
test/                pc-tests en schermsimulatie met echte gegevens
```

### Tests op de pc

De logica (tijd, raster, meetpunt kiezen, JSON verwerken, hoog- en laagwater, maan) en het scherm kun je zonder board testen. Je hebt een C/C++-compiler, [LVGL 8.3.11](https://github.com/lvgl/lvgl/tree/v8.3.11) en [ArduinoJson 7](https://github.com/bblanchon/ArduinoJson) nodig:

```sh
LVGL_DIR=~/src/lvgl ARDUINOJSON_DIR=~/src/ArduinoJson test/host/run.sh
```

Dit schrijft ook schermafdrukken (`.ppm`) naar `test/host/`, voor het ronde scherm, (met voorvoegsel `breed_`) voor het brede scherm en (met voorvoegsel `klein_`) voor het kleine scherm.

Alleen de logica (zonder LVGL, in een paar seconden, met AddressSanitizer): `ARDUINOJSON_DIR=~/src/ArduinoJson test/host/run.sh logica`.

### Alle tests op een rij

| Wat | Hoe | Test o.a. |
|---|---|---|
| Firmware | `test/host/run.sh` | tijd, raster, JSON van Rijkswaterstaat (ook kapotte antwoorden), HW/LW met agger (Hoek van Holland) en vlakke bodem (Dordrecht), grenzen en alarm, maan/zon, spring- en doodtij, meetpunten- en grenzentabel, schermopbouw en touch op alle drie de schermen |
| Android | `cd android && ./build.sh test` | dezelfde logica in Java (`test/HostTest.java`, `test/LogicTest.java`) |
| iOS | `cd ios && ./test.sh` (Mac met Xcode) | dezelfde logica in Swift plus de vaarplanner: stroom mee/tegen, te sterke stroom, Prins Hendrikbrug, beste vertrektijd, aankomen om (`Tests/main.swift`) |
| Samenhang | `python3 tools/controleer_samenhang.py` | firmware, Android en iOS hebben dezelfde meetpunten, grenzen en testgegevens, en alleen https-adressen |

Op GitHub draaien deze tests vanzelf bij elke push (workflows in `.github/workflows/`): firmware-tests en compileren voor alle drie de schermen, Android-tests en -build, en de iOS-tests op een Mac (alleen als er iets in `ios/` verandert).

### Een ander board toevoegen

Maak `src/board_<naam>.cpp` met de functies uit `src/board.h`, voeg in `board.h` de schermmaat toe en maak in `platformio.ini` een environment die `-DBOARD_WAVESHARE_<NAAM>` zet. De opmaak van het scherm volgt uit de breedte en hoogte: is het scherm duidelijk breder dan hoog, dan krijg je de brede opmaak, en is het hoogstens 400×300, dan de kleine. Een staand paneel kun je liggend gebruiken met `LCD_ROTATION` in `board.h`; LVGL draait dan beeld en touch mee.

## Aannames en beperkingen

- De pinnen en de initialisatie van het scherm komen uit de Waveshare wiki en de demo-code van Waveshare (2.8C) en uit de boardconfiguratie van [ESP32_Display_Panel](https://github.com/esp-arduino-libs/ESP32_Display_Panel) (4.3B) en uit de [Arduino-voorbeelden van Waveshare](https://github.com/waveshareteam/ESP32-C5-Touch-LCD-2.8) (C5).
- Op het kleine scherm wordt het beeld in software gedraaid (het paneel is staand) en bij een venster van meer dan 22 uur toont de grafiek een punt per 20 minuten in plaats van per 10.
- Op de 4.3B kan de achtergrondverlichting alleen aan of uit. Helderheid en de nachtstand worden daar gemaakt door de kleuren donkerder te maken; zwart blijft dan iets lichter dan op het ronde scherm.
- De verbinding met Rijkswaterstaat gebruikt HTTPS zonder certificaatcontrole. Het gaat om openbare data zonder inloggegevens, en zo blijft de firmware werken als Rijkswaterstaat van certificaat wisselt.
- Alle waarden zijn in cm t.o.v. NAP. Meetpunten zonder waterhoogte t.o.v. NAP worden niet ondersteund.

## Bronnen

**Bron: Rijkswaterstaat.** Alle waterstanden, verwachtingen, het astronomisch getij, de meetpunten en de alarmgrenzen in de firmware en de apps komen van Rijkswaterstaat:

| Wat | Dienst van Rijkswaterstaat | Gebruikt in |
| --- | --- | --- |
| Meting, verwachting en astronomisch getij (waterhoogte t.o.v. NAP), lijst met meetpunten | Waterwebservices (`ddapi20-waterwebservices.rijkswaterstaat.nl`) | firmware, Android, iOS |
| Grenswaarden voor het alarm (verlaagd, licht verhoogd, verhoogd, hoogwater, extreem) | [Waterinfo](https://waterinfo.rws.nl/) | firmware, Android, iOS |
| Stroomverwachting op de Merwede, Oude Maas en Kil | [RWSOS](https://rwsos.rws.nl/viewer/map/rmm/stroming) | vaarplanner in de iOS-app |

Meer over deze gegevens:

- [Over waterdata](https://rijkswaterstaatdata.nl/onze-data/waterdata/) op het Centraal Toegangspunt Data van Rijkswaterstaat: welke waterdata er zijn, waarvoor ze gebruikt worden en hoe je ze kunt raadplegen.
- [Open data bij Rijkswaterstaat](https://www.rijkswaterstaat.nl/zakelijk/open-data): Rijkswaterstaat werkt volgens "open, tenzij"; hergebruik van de data is toegestaan. Er is geen account of API-sleutel nodig.
- [Copyright](https://www.rijkswaterstaat.nl/copyright): de inhoud van de site van Rijkswaterstaat valt onder de Creative Commons zero-verklaring (CC0). Rijkswaterstaat vraagt bij hergebruik de vermelding "Bron: Rijkswaterstaat", en dat een afgeleid werk niet de indruk wekt dat Rijkswaterstaat erachter staat.

Dit project is niet van Rijkswaterstaat en wordt niet door Rijkswaterstaat ondersteund. De waarden kunnen afwijken of ontbreken; kijk voor officiële informatie op [Waterinfo](https://waterinfo.rws.nl/).

Overige bronnen:

- **Wind** (alleen de vaarplanner in de iOS-app): [weerdata door Open-Meteo.com](https://open-meteo.com/), onder [CC BY 4.0](https://open-meteo.com/en/licence). Open-Meteo vraagt een vermelding met link bij de getoonde gegevens; die staat in de vaarplanner en in de instellingen.
- **Zon en maan** worden zelf berekend uit de datum en de plek; daar is geen bron voor nodig.
- **Lettertype:** Montserrat (SIL Open Font License).

## Licentie

[GPL-3.0](LICENSE): je mag het vrij gebruiken en aanpassen, zolang afgeleide versies ook onder GPL-3.0 open source blijven.

Dit project is niet verbonden aan Rijkswaterstaat of Waveshare.

---

## English

Firmware for a Waveshare ESP32 touch display (round, wide or small) that shows the current water level of the nearest Rijkswaterstaat (Dutch water authority) gauge, with a graph of the measured level, the forecast and the astronomical tide. It also shows the next high and low water (including the double low water, *agger*, that occurs on parts of the Dutch coast), the surge relative to the astronomical tide and the moon phase. Tap the graph to cycle between 3, 6, 12 and 24 hours back and ahead; long-press it or tap the gear for settings (1 to 24 hours back and ahead, brightness).

**Hardware:** Waveshare ESP32-S3-Touch-LCD-2.8C (round, 480×480, ST7701S, GT911 touch; PlatformIO environment `waveshare-2_8c`, the default) or Waveshare ESP32-S3-Touch-LCD-4.3B (800×480, ST7262, GT911 touch, CH422G expander; environment `waveshare-4_3b`). On the 4.3B the backlight is on/off only, so brightness is done in software. The wide screen gets its own layout with a full-width graph. The small Waveshare ESP32-C5-Touch-LCD-2.8 (240×320 ST7789 over SPI, used in landscape as 320×240, CST3530 touch, CH32V003 expander; environment `waveshare-c5-2_8`) gets a compact layout; set `SCHERM_DRAAIING 3` in `secrets.h` if the picture is upside down.

**Quick start:**

1. Install VS Code with the PlatformIO IDE extension and open this folder.
2. Copy `include/secrets.example.h` to `include/secrets.h` and fill in your Wi-Fi and location (decimal degrees). Optionally set `STATION_CODE` to one of the codes in `include/stations.h`.
3. Connect the board, pick the environment for your board in the PlatformIO status bar and click Upload (`pio run -e waveshare-4_3b -t upload` for the 4.3B).

**Data:** source: Rijkswaterstaat. Water levels, forecasts, astronomical tide and the station list come from the public Rijkswaterstaat Waterwebservices (`ddapi20-waterwebservices.rijkswaterstaat.nl`), warning levels from [Waterinfo](https://waterinfo.rws.nl/), and the current forecast in the iOS boat planner from [RWSOS](https://rwsos.rws.nl/viewer/map/rmm/stroming). Rijkswaterstaat publishes these as open data, no account or API key needed; see [About water data](https://rijkswaterstaatdata.nl/onze-data/waterdata/) and [Open data](https://www.rijkswaterstaat.nl/zakelijk/open-data) (Dutch). Wind in the iOS boat planner: [weather data by Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0). The built-in station list contains all 307 gauges that measure water level relative to NAP, with flags for which also provide a forecast and astronomical tide; regenerate it with `python3 tools/genereer_stations.py`.

Not affiliated with Rijkswaterstaat or Waveshare. License: GPL-3.0.
