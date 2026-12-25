# Waterstand op een ESP32-scherm

*[Terug naar het overzicht](../README.md) · [English](screens.md)*

Firmware voor drie touchschermen van Waveshare (rond, breed en klein) die de actuele waterstand tonen van het dichtstbijzijnde meetpunt van Rijkswaterstaat, met een grafiek van meting, verwachting en astronomisch getij. Het scherm is een vaste waterstandsklok: aansluiten op een USB-lader en hij ververst zichzelf.

![Het ronde scherm met gegevens van Hoek van Holland](scherm.png)

*Schermafdruk uit de pc-simulatie met echte gegevens van Hoek van Holland. Onderaan staat een agger: een dubbel laagwater.*

![Hetzelfde op het brede 4,3 inch scherm](scherm_breed.png)

*Op het brede scherm (800×480) loopt de grafiek over de hele breedte.*

![Hetzelfde op het kleine 2,8 inch scherm](scherm_klein.png)

*Op het kleine scherm (320×240, liggend) staat alles compacter: HW en LW naast het getal, de grafiek eronder.*

## Wat het doet

- Kiest het dichtstbijzijnde Rijkswaterstaat-meetpunt bij de locatie die je instelt, of een meetpunt dat je op het scherm kiest.
- Toont de laatst gemeten waterstand in cm t.o.v. NAP (op zee t.o.v. gemiddeld zeeniveau, cm MSL), met tijdstip, afstand van je plaats tot het meetpunt en hoe snel het water stijgt of daalt (cm per uur).
- Toont de verwachting en het astronomisch getij, en de **opzet**: hoeveel de meting boven (of onder) het astronomisch getij ligt, bijvoorbeeld door wind.
- Tekent een grafiek met drie lijnen:
  - **meting** (blauw, dik): gemeten waterstand
  - **verwachting** (koraalrood): verwachte waterstand
  - **astronomisch** (grijs, gestippeld): astronomisch getij
- Toont het eerstvolgende **hoogwater** en **laagwater**, met de dag erbij als het niet vandaag is. Oranje letters komen uit de verwachting, grijze zijn alleen astronomisch getij. Bij een **agger** (dubbel laagwater, zoals bij Hoek van Holland) staat daaronder het andere laagwater van het paar.
- Toont de **maan** met het verlichte percentage en **springtij** of **doodtij**. Tik erop voor zon en maan op/onder, schemering en een getijklok.
- **Alarm** met de grenswaarden van Rijkswaterstaat (of een eigen grens), **nachtmodus**, en de **wind**, **watertemperatuur** en **afvoer** van Rijn en Maas.
- **Getijkalender** met hoog- en laagwater, getijverschil, springtij en doodtij per dag, en hoogtes t.o.v. **ALAT** (zeekaart) bij 77 meetpunten.
- Teksten in het Nederlands of het Engels.
- De grafiek start op 12 uur terug en 12 uur vooruit (instelbaar van 1 tot 24 uur elk). Met twee vingers zoom je van 1 tot 48 uur in beeld; er is gegevens voor 48 uur terug en 48 uur vooruit.
- Haalt elke 5 minuten nieuwe gegevens op (Rijkswaterstaat meet elke 10 minuten). Zijn de gegevens ouder dan 25 minuten, dan wordt de statusregel geel en staan de tijd en de leeftijd erbij.

Wat de schermen wel en niet hebben vergeleken met de apps, staat in de [functietabel](../README.md#functies-per-platform).

## Hardware

Je kiest het board met de PlatformIO-environment (zie *Flashen*).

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
3. Download dit project: `git clone https://github.com/doc-nl/waterstand.git` (of via *Code → Download ZIP* op GitHub).
4. Open de map in VS Code. PlatformIO downloadt de eerste keer zelf de compiler, het Arduino-framework (Arduino-ESP32 3.3 via [pioarduino](https://github.com/pioarduino/platform-espressif32)) en de bibliotheken (LVGL 8.3 en ArduinoJson 7). Dat kan een paar minuten duren.

### 2. Configuratie (niet nodig)

Wifi en je plaats stel je na het flashen in op het scherm zelf; zie *Eerste start*. Je hoeft geen code aan te passen.

Wil je iets vast in de firmware zetten? Kopieer dan `include/secrets.example.h` naar `include/secrets.h` en haal de `//` weg voor de regels die je invult: wifi (`WIFI_SSID`, `WIFI_PASSWORD`), een exacte locatie (`LOCATION_LAT`, `LOCATION_LON`) of een vast meetpunt (`STATION_CODE`, codes in [`include/stations.h`](../include/stations.h)). Een scherm met een al ingevulde `secrets.h` blijft na een update gewoon werken. Wat je op het scherm kiest gaat voor op `secrets.h`.

Andere instellingen, zoals tijdzone, helderheid en het standaardvenster, staan met uitleg in [`include/config.h`](../include/config.h). Je kunt ze overschrijven door ze in `secrets.h` te definiëren.

`secrets.h` staat in `.gitignore`, dus je wifiwachtwoord komt nooit op GitHub.

### 3. Flashen

1. Sluit het board aan met USB-C.
2. Kies het board: klik in de blauwe balk onderaan VS Code op de environment (`env:waveshare-2_8c`) en kies `env:waveshare-4_3b` als je het brede 4,3 inch scherm hebt, of `env:waveshare-c5-2_8` voor het kleine ESP32-C5-scherm.
3. Klik in de blauwe balk op **→ (Upload)**, of draai `pio run -e waveshare-2_8c -t upload` (rond), `pio run -e waveshare-4_3b -t upload` (breed) of `pio run -e waveshare-c5-2_8 -t upload` (klein).
4. Lukt uploaden niet? Houd de **BOOT**-knop ingedrukt, druk kort op **RESET** en laat BOOT los. Probeer dan opnieuw.
5. Staat het beeld op het kleine scherm ondersteboven? Zet dan `#define SCHERM_DRAAIING 3` in `secrets.h` en flash opnieuw (standaard is 1).
6. Via **Serial Monitor** (stekkertje in de blauwe balk, 115200 baud) zie je welk meetpunt gekozen is en of het ophalen lukt.

### 4. Eerste start

Liever Engels? Onder de lijst met netwerken staat **English**; het scherm start dan opnieuw in die taal.

1. Het scherm zoekt wifinetwerken. Tik op het jouwe en typ het wachtwoord. De ronde en de brede versie kunnen alleen 2,4 GHz. Is je netwerk verborgen, kies dan **Ander netwerk**.
2. Kies je plaats. Tik op **Bepaal via wifi in de buurt**, dan zoekt het scherm zelf op waar je bent (zie hieronder). Of typ de eerste letters van je meetpunt of plaats en tik de naam aan. Met **OK** zie je de hele lijst. Het scherm kiest het dichtstbijzijnde meetpunt en gebruikt de plaats ook voor zon, maan en de automatische nachtmodus.

![Wachtwoord typen](wifi.png) ![Plaats kiezen](plaats.png)

Beide worden op het scherm bewaard. Verhuisd of een andere router? Je plaats wijzig je in de instellingen bij **Meetpunt**, met de knop **Bij** en je plaatsnaam linksboven. De knop **Wifi** staat ook in de instellingen. Een nieuw netwerk wordt pas bewaard als het verbinden gelukt is. Kies je een andere plaats, dan staat het meetpunt weer op automatisch.

Het wifiwachtwoord staat onversleuteld in het geheugen van het board, net als wanneer je het in de firmware zet. Wis het board voordat je het weggeeft: `pio run -e waveshare-2_8c -t erase` (met de environment van je board).

De plaatsen (bijna 2.000, vanaf ongeveer 500 inwoners) staan in [`include/plaatsenlijst.h`](../include/plaatsenlijst.h), gemaakt met `tools/genereer_plaatsen.py` uit [GeoNames](https://www.geonames.org) (CC BY 4.0). Zoeken gaat zonder internet. Je kunt ook op de naam van een meetpunt zoeken.

**Bepaal via wifi in de buurt** gebruikt [beaconDB](https://beacondb.net), een vrije dienst die weet waar wifinetwerken staan. Alleen als je op de knop tikt, stuurt het scherm de adressen (MAC) en de sterkte van de netwerken om je heen naar beaconDB, zonder de namen. Verborgen netwerken en netwerken waarvan de naam op `_nomap` eindigt gaan niet mee. Er zijn minstens twee netwerken nodig. Kent beaconDB ze niet, typ dan je plaats. Zie [PRIVACY.md](../PRIVACY.md).

## Bediening

- **Sleep met één vinger** over de grafiek: de cursorlijn loopt mee, en het grote getal en de legenda tonen de stand op dat tijdstip (in de kleur van de lijn).
- **Twee vingers**: knijp om traploos te zoomen (1 tot 48 uur in beeld) en beweeg samen opzij om te schuiven. **Dubbeltik**, of tik op de knop **Nu**, om terug te gaan naar nu. **Tik** op de grafiek om de lijn direct naar dat moment te zetten.
- **Veeg over de naam of het getal** voor het volgende (naar links) of vorige meetpunt op afstand.
- **Tik op de naam**: past een lange naam niet, dan schuift hij één keer door zodat je de rest ziet.
- **Lang drukken op de grafiek** of tikken op het **tandwiel**: instellingen. Daar kies je het meetpunt, het aantal uren terug en vooruit (1 tot 24), de helderheid, de nachtmodus, het alarm, **Alle meetpunten**, **Weergave** en de **wifi**. Onder **Uitleg** staan de lijnen, de bediening, de instellingen, de agger, de grenzen, de hoogtes en de bronnen. Tik op het **kruisje** bovenaan om op te slaan.
- **Meetpunt kiezen**: tik in de instellingen op het meetpunt. Linksboven staat de plaats waarvandaan de afstanden gelden; tik erop om een andere te kiezen. Met **Dichtbij** en **A-Z** sorteer je op afstand of op naam. Je ziet er 40 per keer; met **Meer meetpunten** blader je verder. Kies **Automatisch** voor het dichtstbijzijnde. De keuze wordt onthouden en gaat voor op `STATION_CODE`.
- **Tik op de maan**: *Zon en maan* met zon op/onder, burgerlijke en nautische schemering, maan op/onder, de maanfase en een getijklok. De wijzer staat op de maanfase; blauw is springtij, grijs is doodtij. De dag komt uit het echte getijverschil bij het meetpunt. Op het kleine scherm staat de maan klein naast het tandwiel; tik erop voor alles.
- **Getijkalender**: tik op HW en LW, of op het kalendertje naast het tandwiel (niet op het kleine scherm). Je ziet vier weken vanaf vandaag, met laagwater links, hoogwater rechts en het getijverschil per dag. **Springtij** is de dag met het grootste verschil na nieuwe of volle maan, **doodtij** die met het kleinste na een kwartier. Onderaan blader je naar de volgende vier weken, zover als Rijkswaterstaat het getij heeft berekend. Het is astronomisch getij, zonder wind en afvoer.
- **Weergave** (in de instellingen): schakelaars voor wind, watertemperatuur en rivierafvoer, hoogte t.o.v. ALAT, en de taal (Nederlands of English; het scherm start dan opnieuw).
- **Hoogte t.o.v. ALAT**: alle hoogtes ten opzichte van het vlak van de zeekaart, bij de 77 meetpunten waarvoor dat bekend is. Andere meetpunten blijven in cm NAP. Een eigen grens blijft op dezelfde hoogte.
- **Wind**: "Wind ZW 4 Bft, stoten 6", uit een weermodel van Open-Meteo. Stoten staan er als ze minstens 2 Beaufort zwaarder zijn. Wind, water en een agger wisselen elkaar af als ze niet tegelijk passen.
- **Water en afvoer**: onder hoog- en laagwater staat bijvoorbeeld "6,2 °C · Rijn 1.110↑ · Maas 230": de watertemperatuur bij het meetpunt en de afvoer van de Rijn (Lobith) en de Maas (Megen) in m³/s, met een pijl als die de komende 24 uur meer dan 5% stijgt of daalt. Tik op de regel voor details over wind en water. Elk apart uit te zetten bij **Weergave**.
- **Nachtmodus** (Uit, Aan of Auto): alles wordt rood en gedimd, zodat het scherm je ogen 's nachts niet verblindt. Auto doet dat van zonsondergang tot zonsopgang op je locatie. Een tik geeft 30 seconden de gewone kleuren. De nachthelderheid staat in `include/config.h`.
- **Alarm** (Uit, RWS of Eigen): standaard **RWS**, de grenswaarden die Rijkswaterstaat op Waterinfo voor het meetpunt gebruikt (verlaagd, licht verhoogd, verhoogd, hoogwater, extreem). Je kunt ook een eigen grens in cm NAP kiezen. Haalt de meting of de verwachting zo'n grens, dan verschijnt een gekleurde stippellijn in de grafiek, kleurt het vlak tussen lijn en grens mee en staat in de statusregel wanneer, bijvoorbeeld "Verlaagde waterstand om zo 18:20". De grenzen staan in `include/grenzen.h` en worden gemaakt met `tools/genereer_grenzen.py`.
- De gestippelde verticale lijn markeert **nu**. Links daarvan zie je wat er gemeten is, rechts (iets lichter) de verwachting.
- Zonder wifi staat er na een halve minuut "Geen wifi, zie de instellingen"; het scherm blijft het proberen. Bij een ander probleem verschijnt een rode melding onder de naam van het meetpunt. De firmware probeert het na een minuut opnieuw.

![Het instellingenscherm](instellingen.png) ![Zon en maan](maan.png)

Op het brede scherm staan de instellingen in twee kolommen, zonder schuiven:

![Instellingen op het brede scherm](instellingen_breed.png)

De getijkalender en de weergave:

![Getijkalender](kalender.png) ![Weergave](weergave.png)

Op het kleine scherm schuiven de instellingen verticaal, net als op het ronde scherm:

![Instellingen op het kleine scherm](instellingen_klein.png) ![Zon en maan op het kleine scherm](maan_klein.png)

*De schermafdrukken komen uit de pc-simulatie (`test/host/run.sh`) en kunnen op details afwijken van de nieuwste firmware.*

## Hoe het werkt

### Databron

De gegevens komen uit de openbare Waterwebservices van Rijkswaterstaat (`ddapi20-waterwebservices.rijkswaterstaat.nl`); zie [Bronnen](../README.md#bronnen). Er is geen account of API-sleutel nodig. De verbinding is versleuteld (HTTPS) en de firmware controleert het certificaat van de server tegen een paar vaste rootcertificaten in [`include/rws_ca.h`](../include/rws_ca.h) (nu DigiCert Global Root G2), zodat niemand op je wifi valse waterstanden kan tonen. Verandert Rijkswaterstaat ooit van certificaatuitgever, maak het bestand dan opnieuw met `python3 tools/genereer_rws_ca.py`.

De eerste keer haalt de firmware meting, verwachting en astronomisch getij in één aanvraag op (`ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen` zonder procestype, grootheid `WATHTE` t.o.v. `NAP` in compartiment `OW`; op zee t.o.v. `MSL`), voor 48 uur terug tot 48 uur vooruit. Daarna haalt hij bij elke verversing alleen het nieuwe stuk op: de meting vanaf een uur voor de laatste meting en de verwachting vanaf drie uur terug. Elke drie uur weer alles. Eén aanvraag is één versleutelde verbinding, en juist het opzetten daarvan kost op de ESP32 de meeste tijd.

Watertemperatuur en afvoer komen ook van Rijkswaterstaat, elke 15 minuten: de temperatuur van het dichtstbijzijnde meetpunt dat die meet (tot 40 km, lijst in `include/temperatuur.h`), de afvoer van Lobith en Megen met de verwachting. De wind komt van [Open-Meteo](https://open-meteo.com/), op de coördinaten van het meetpunt.

De getijkalender gebruikt de hoog- en laagwatertijden die Rijkswaterstaat zelf berekent (groepering `GETETBRKD2`, op zee `GETETBRKDMSL2`), per 40 dagen in een aanvraag. De bladzijde vanaf vandaag wordt een keer per dag opgehaald, de andere als je erheen bladert.

### Hoog- en laagwater, agger en maan

Hoog- en laagwater worden berekend uit de verwachting van Rijkswaterstaat (of uit het astronomisch getij als er geen verwachting is). Ze staan er alleen bij meetpunten met getij. Een hoogwater is het hoogste punt binnen twee uur aan beide kanten, ook als de top lang en vlak is (Den Helder). Laagwaters zoekt de firmware per periode tussen twee hoogwaters. Liggen er in zo'n periode twee duidelijke dieptepunten, hooguit ongeveer 5 uur uit elkaar en met een opleving van minstens 5 cm ertussen, dan is het een agger. Een rimpel van een paar centimeter vlak na laagwater telt niet mee. Een vlak stuk tijdens het zakken (zoals bij Dordrecht) telt niet als laagwater. Zon, maan en schemering worden berekend uit de datum en de locatie; daar is geen internet voor nodig.

### Meetpunten

De catalogus van Rijkswaterstaat is enkele megabytes groot, te veel voor de ESP32. Daarom staat een lijst van meetpunten in [`include/stations.h`](../include/stations.h): 323 meetpunten waar Rijkswaterstaat de waterstand meet, ook op meren, rivieren en kanalen. Daarvan liggen er 13 op zee (12 platforms en meetpalen op de Noordzee en Kralendijk op Bonaire); die meten t.o.v. gemiddeld zeeniveau (MSL). Per meetpunt staat erbij of het ook een verwachting en een astronomisch getij levert.

- Standaard gebruikt de firmware de 170 meetpunten met een verwachting, een astronomisch getij of op zee, voor de automatische keuze en in de keuzelijst.
- Zet je in de instellingen **Alle meetpunten** aan, dan staan ook de meetpunten met alleen een meting in de lijst (zoals Nijkerk, Nuldernauw), met "alleen meting" eronder. Je ziet dan de gemeten lijn, zonder hoog- en laagwater. **Automatisch** neemt zo'n meetpunt alleen als het minstens 5 km dichterbij ligt dan het dichtstbijzijnde meetpunt met verwachting.
- Levert een getijstation even geen astronomisch getij, dan komt dat van het dichtstbijzijnde meetpunt binnen 15 km dat het wel heeft (niet op zee: een platform leent geen getij van een buur).
- Duitse en Belgische meetpunten staan bewust alleen in de apps, niet op de schermen.

Dezelfde lijst staat in de Android- en iOS-app; `tools/controleer_samenhang.py` controleert dat. Header opnieuw maken uit de bewaarde bestanden in `tools/`:

```sh
python3 tools/genereer_stations.py
```

### Code

```
src/main.cpp          opstarten, wifi, tijd, ophaaltaak
src/board.h           wat de firmware van het board gebruikt (scherm, touch, verlichting)
src/board_2_8c.cpp    rond 2.8C: ST7701S + RGB, IO-expander TCA9554
src/board_4_3b.cpp    breed 4.3B: ST7262 RGB, IO-expander CH422G
src/board_c5_2_8.cpp  klein C5: ST7789 via SPI, touch CST3530, IO-expander CH32V003
src/gt911.*           touchcontroller (rond en breed)
src/rws.*             aanvragen bij Rijkswaterstaat
src/rws_parse.h       JSON-antwoord verwerken
src/extra.*           wind, watertemperatuur en afvoer
src/wind.h            antwoord van Open-Meteo, Beaufort en windrichting
src/getij.*           getijkalender: getijverschil, springtij en doodtij
src/waterdata.*       tijdraster, hoog- en laagwater, agger, grenzen, dichtstbijzijnde meetpunt
src/astro.*           zon en maan op/onder, schemering, maanfase
src/ui.*              scherm met LVGL 8 (opmaak voor rond, breed en klein)
src/ui_instellen.*    wifi en plaats kiezen op het scherm
src/ui_kalender.*     getijkalender op het scherm
src/taal.*            Nederlands of Engels; taal_en.h komt uit vertalingen/en.txt (tools/vertalingen.py)
src/netwerk.*         wifinetwerken zoeken, verbinden en bewaren
src/plaatsen.*        plaatsen zoeken op naam
src/plek.*            locatie bepalen via wifi in de buurt (beaconDB)
src/fonts/            lettertypen (Montserrat), gemaakt met tools/genereer_fonts.sh
include/config.h      instellingen met standaardwaarden
include/stations.h    gegenereerde lijst met meetpunten
include/grenzen.h     gegenereerde alarmgrenzen per meetpunt
include/alat.h        gegenereerde lijst: NAP boven ALAT per meetpunt
include/versie.h      versienummer, gelijk aan de apps
include/temperatuur.h gegenereerde lijst met temperatuurmeetpunten
include/plaatsenlijst.h gegenereerde lijst met plaatsen (GeoNames)
include/rws_ca.h      rootcertificaten voor de HTTPS-verbinding
include/beacondb_ca.h rootcertificaten voor beaconDB
tools/                scripts voor meetpunten, plaatsen, grenzen, certificaten en lettertypen
test/                 pc-tests en schermsimulatie met echte gegevens
```

### Tests op de pc

De logica en het scherm kun je zonder board testen. Je hebt een C/C++-compiler, [LVGL 8.3.11](https://github.com/lvgl/lvgl/tree/v8.3.11) en [ArduinoJson 7](https://github.com/bblanchon/ArduinoJson) nodig:

```sh
LVGL_DIR=~/src/lvgl ARDUINOJSON_DIR=~/src/ArduinoJson test/host/run.sh
```

Dit schrijft ook schermafdrukken (`.ppm`) naar `test/host/`, voor het ronde scherm, (met voorvoegsel `breed_`) voor het brede scherm en (met voorvoegsel `klein_`) voor het kleine scherm; met `en_` ervoor in het Engels. Alleen de logica (zonder LVGL, in een paar seconden, met AddressSanitizer): `ARDUINOJSON_DIR=~/src/ArduinoJson test/host/run.sh logica`. Een overzicht van alle tests van het project staat in de [README](../README.md#tests).

### Een ander board toevoegen

Maak `src/board_<naam>.cpp` met de functies uit `src/board.h`, voeg in `board.h` de schermmaat toe en maak in `platformio.ini` een environment die `-DBOARD_WAVESHARE_<NAAM>` zet. De opmaak van het scherm volgt uit de breedte en hoogte: is het scherm duidelijk breder dan hoog, dan krijg je de brede opmaak, en is het hoogstens 400×300, dan de kleine. Een staand paneel kun je liggend gebruiken met `LCD_ROTATION` in `board.h`; LVGL draait dan beeld en touch mee.

## Aannames en beperkingen

- De pinnen en de initialisatie van het scherm komen uit de Waveshare wiki en de demo-code van Waveshare (2.8C), uit de boardconfiguratie van [ESP32_Display_Panel](https://github.com/esp-arduino-libs/ESP32_Display_Panel) (4.3B) en uit de [Arduino-voorbeelden van Waveshare](https://github.com/waveshareteam/ESP32-C5-Touch-LCD-2.8) (C5).
- Op het kleine scherm wordt het beeld in software gedraaid (het paneel is staand) en bij meer dan 22 uur in beeld toont de grafiek een punt per 20 minuten in plaats van per 10.
- Op de 4.3B kan de achtergrondverlichting alleen aan of uit. Helderheid en de nachtmodus worden daar gemaakt door de kleuren donkerder te maken; zwart blijft dan iets lichter dan op het ronde scherm.
- Het venster blijft op de schermen 1 tot 24 uur terug en vooruit (in de apps tot 48), omdat zoomen op een ESP32 trager gaat.
- Alleen Nederlandse meetpunten van Rijkswaterstaat; geen Duitse of Belgische.
- De plaatsenlijst bevat alleen Nederlandse plaatsen vanaf ongeveer 500 inwoners. Staat je dorp er niet bij, kies dan een plaats in de buurt of zoek op de naam van een meetpunt.
- Meldingen, widgets, de kaart en de echte waterdiepte uit de kaartdiepte zitten alleen in de apps.

---

## English

The full English version of this guide is in [screens.md](screens.md).
