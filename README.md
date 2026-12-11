# Waterstand

*[English below](#english)*

**De actuele waterstand van het dichtstbijzijnde meetpunt van Rijkswaterstaat, met een grafiek van meting, verwachting en astronomisch getij. Voor iPhone en iPad, voor Android, en als vaste waterstandsklok op een ESP32-touchscherm.**

| ESP32-scherm | iPhone | Android |
|:---:|:---:|:---:|
| ![Het ronde ESP32-scherm](docs/scherm.png) | ![De iPhone-app](docs/iphone.png) | ![De Android-app](android/docs/scherm.png) |
| rond, breed of klein touchscherm van Waveshare | iOS 17 en nieuwer, ook iPad | Android 8.0 en nieuwer |

Alle drie tonen hetzelfde: het grote getal met hoe snel het water stijgt of daalt, de opzet ten opzichte van het astronomisch getij, het eerstvolgende hoog- en laagwater (ook de agger, het dubbele laagwater), de maan met springtij en doodtij, en een alarm met de grenswaarden van Rijkswaterstaat. Er is geen account, geen reclame en geen tracking.

## Platforms

| | Waar | Huidige versie | Hoe krijg je het |
|---|---|---|---|
| **ESP32-schermen** | hoofdmap (`src/`, `include/`, `platformio.ini`) | firmware op `main` | zelf flashen met VS Code en PlatformIO: [handleiding](docs/schermen.md) |
| **iOS** (iPhone, iPad) | [`ios/`](ios/) | 2.3 (build 14) | zelf bouwen met Xcode: [handleiding](ios/README.md). De App Store-vermelding is in voorbereiding. |
| **Android** | [`android/`](android/) | 3.1 (versiecode 22) | zelf bouwen met Android Studio of `build.sh`: [handleiding](android/README.md). Google Play volgt na een testperiode. |

### Ondersteunde schermen

| | Rond | Breed | Klein |
|---|---|---|---|
| Board | [ESP32-S3-Touch-LCD-2.8C](https://www.waveshare.com/wiki/ESP32-S3-Touch-LCD-2.8C) | [ESP32-S3-Touch-LCD-4.3B](https://docs.waveshare.com/ESP32-S3-Touch-LCD-4.3B) | [ESP32-C5-Touch-LCD-2.8](https://docs.waveshare.com/ESP32-C5-Touch-LCD-2.8) |
| Scherm | rond, 480×480 | 800×480 | 320×240 (liggend) |
| PlatformIO-environment | `waveshare-2_8c` (standaard) | `waveshare-4_3b` | `waveshare-c5-2_8` |

## Functies per platform

✓ = ja, – = nee. De apps voor iOS en Android hebben dezelfde functies; de schermen zijn bedoeld als vaste klok aan de muur of op het bureau en hebben er iets minder.

| Functie | ESP32-schermen | iOS | Android |
|---|:---:|:---:|:---:|
| **Waterstand en grafiek** | | | |
| Meting, verwachting en astronomisch getij in één grafiek | ✓ | ✓ | ✓ |
| Groot getal met trend (cm per uur) en opzet | ✓ | ✓ | ✓ |
| Hoog- en laagwater, met agger | ✓ | ✓ | ✓ |
| Cursor met één vinger, knijpen en schuiven met twee, dubbeltik = nu | ✓ | ✓ | ✓ |
| Venster bij het starten (uren terug en vooruit) | 1 tot 24 uur | 1 tot 48 uur | 1 tot 48 uur |
| Uitzoomen tot | 48 uur in beeld | 96 uur (4 dagen) | 96 uur (4 dagen) |
| Ververst elke 5 minuten | ✓ (altijd aan) | ✓ (als de app open is) | ✓ (als de app open is) |
| Laatste gegevens bewaard, grafiek staat meteen bij openen | – | ✓ | ✓ |
| **Meetpunten** | | | |
| Nederland: 323 meetpunten van Rijkswaterstaat, waarvan 13 op zee (cm MSL) | ✓ | ✓ | ✓ |
| Meetpunten met alleen een meting achter een schakelaar | ✓ | ✓ | ✓ |
| Automatisch het dichtstbijzijnde meetpunt | ✓ (vaste plek in `secrets.h`) | ✓ (locatie van je telefoon) | ✓ (locatie van je telefoon) |
| Meetpunt kiezen uit een lijst | ✓ (op afstand) | ✓ (afstand of naam, met zoeken) | ✓ (afstand of naam) |
| Meetpunt kiezen op een kaart | – | ✓ | ✓ |
| Vegen naar het volgende meetpunt | ✓ | ✓ | ✓ |
| Duitsland (PEGELONLINE en BSH) en België (HIC) | – (bewust) | ✓ | ✓ |
| **Extra** | | | |
| Alarm: grenzen van Rijkswaterstaat of een eigen niveau | ✓ | ✓ | ✓ |
| Nachtmodus (rood en gedimd) | ✓ (Auto = zonsondergang tot zonsopgang) | ✓ (Auto = donker thema) | ✓ (Auto = donker thema) |
| Zon en maan: op/onder, schemering, maanfase, getijklok | ✓ | ✓ | ✓ |
| Getijverschil voor de komende vier weken (staafjes) | – | ✓ | ✓ |
| Watertemperatuur en afvoer van Rijn en Maas | ✓ | ✓ | ✓ |
| Uitleg over het getij en de bediening | ✓ | ✓ | ✓ |
| Widgets op het beginscherm, elk met een eigen meetpunt | – | ✓ | ✓ |
| Stromingplanner (test): beste vertrektijd tussen Dordrecht en de Kil, met stroming, wind en de doorvaarthoogte bij de brug | – | ✓ | ✓ |
| Scherm aan laten (als vaste klok aan de lader) | altijd aan | ✓ | ✓ |
| "Wat is er nieuw" per versie | – | ✓ | ✓ |
| Liggend en staand | vaste opmaak per scherm | ✓ | ✓ |

## Snel beginnen

- **ESP32-scherm**: open de map in VS Code met PlatformIO, kopieer `include/secrets.example.h` naar `include/secrets.h` met je wifi en locatie, kies het board en klik op Upload. Alles staat in [docs/schermen.md](docs/schermen.md).
- **iPhone of iPad**: open `ios/Waterstand.xcodeproj` in Xcode (16 of nieuwer) en druk op Run. Met een gratis Apple-ID kun je hem ook op je eigen iPhone zetten. Zie [ios/README.md](ios/README.md).
- **Android**: open `android/` in Android Studio en klik op Run, of bouw zonder Android Studio met `android/build.sh`. Zie [android/README.md](android/README.md).

## Opbouw van de repository

```
src/, include/, platformio.ini   firmware voor de ESP32-schermen (PlatformIO, Arduino, LVGL 8)
docs/                            handleiding en schermafdrukken van de schermen
test/                            pc-tests en schermsimulatie, met echte antwoorden van Rijkswaterstaat
tools/                           scripts: meetpunten, alarmgrenzen, certificaten, lettertypen, samenhang
ios/                             iOS-app (SwiftUI) met widgets en tests
android/                         Android-app (Java, zonder bibliotheken) met widgets en tests
.github/workflows/               tests en builds op GitHub voor alle drie
PRIVACY.md                       privacyverklaring voor de apps en de schermen
```

De logica (raster van 10 minuten, hoog- en laagwater, agger, alarmgrenzen, maan) is op alle drie de platforms dezelfde, in C++, Swift en Java. De meetpunten en grenzen worden met scripts uit dezelfde bestanden gemaakt.

## Tests

| Wat | Hoe | Test o.a. |
|---|---|---|
| Firmware | `test/host/run.sh` | tijd, raster, JSON van Rijkswaterstaat (ook kapotte antwoorden), HW/LW met agger (Hoek van Holland) en vlakke bodem (Dordrecht), grenzen en alarm, maan en zon, schermopbouw en touch op alle drie de schermen |
| Android | `cd android && ./build.sh test` | dezelfde logica in Java |
| iOS | `cd ios && ./test.sh` en `swift test` (Mac met Xcode) | dezelfde logica in Swift, ophalen met nagebootst netwerk, en de stromingplanner |
| Samenhang | `python3 tools/controleer_samenhang.py` | firmware, Android en iOS hebben dezelfde meetpunten, grenzen en testgegevens, en alleen https-adressen |

Op GitHub draaien deze tests vanzelf bij elke push (`.github/workflows/`): firmware-tests en compileren voor alle drie de schermen, Android-tests en -build, en de iOS-tests op een Mac (alleen als er iets in `ios/` verandert).

## Bronnen

**Bron: Rijkswaterstaat.** Alle Nederlandse waterstanden, verwachtingen, het astronomisch getij, de meetpunten, de watertemperatuur, de afvoer en de alarmgrenzen komen van Rijkswaterstaat:

| Wat | Dienst van Rijkswaterstaat | Gebruikt in |
| --- | --- | --- |
| Meting, verwachting en astronomisch getij, watertemperatuur, afvoer, lijst met meetpunten | Waterwebservices (`ddapi20-waterwebservices.rijkswaterstaat.nl`) | schermen, iOS, Android |
| Grenswaarden voor het alarm (verlaagd, licht verhoogd, verhoogd, hoogwater, extreem) | [Waterinfo](https://waterinfo.rws.nl/) | schermen, iOS, Android |
| Stroomverwachting op de Merwede, Oude Maas en Kil | [RWSOS](https://rwsos.rws.nl/viewer/map/rmm/stroming) | stromingplanner in de apps |

Meer over deze gegevens:

- [Over waterdata](https://rijkswaterstaatdata.nl/onze-data/waterdata/) op het Centraal Toegangspunt Data van Rijkswaterstaat: welke waterdata er zijn, waarvoor ze gebruikt worden en hoe je ze kunt raadplegen.
- [Open data bij Rijkswaterstaat](https://www.rijkswaterstaat.nl/zakelijk/open-data): Rijkswaterstaat werkt volgens "open, tenzij"; hergebruik van de data is toegestaan. Er is geen account of API-sleutel nodig.
- [Copyright](https://www.rijkswaterstaat.nl/copyright): de inhoud van de site van Rijkswaterstaat valt onder de Creative Commons zero-verklaring (CC0). Rijkswaterstaat vraagt bij hergebruik de vermelding "Bron: Rijkswaterstaat", en dat een afgeleid werk niet de indruk wekt dat Rijkswaterstaat erachter staat.

Dit project is niet van Rijkswaterstaat en wordt niet door Rijkswaterstaat ondersteund. De waarden kunnen afwijken of ontbreken; kijk voor officiële informatie op [Waterinfo](https://waterinfo.rws.nl/).

Overige bronnen (alleen in de apps):

| Wat | Bron | Licentie |
| --- | --- | --- |
| Duitse meetpunten en waterstanden | [PEGELONLINE](https://www.pegelonline.wsv.de/) van de Wasserstraßen- und Schifffahrtsverwaltung des Bundes (WSV) | [DL-DE Zero 2.0](https://www.govdata.de/dl-de/zero-2-0) |
| Astronomisch getij en verwachting aan de Duitse kust | [BSH](https://www.bsh.de/) (Bundesamt für Seeschifffahrt und Hydrographie) | CC BY 4.0 |
| Belgische getijpunten (cm TAW) | [Hydrologisch Informatiecentrum](https://www.waterinfo.vlaanderen.be/) van het Waterbouwkundig Laboratorium | volgens de voorwaarden van het HIC; geautomatiseerd gebruik zonder token is beperkt |
| Wind in de stromingplanner | [weerdata door Open-Meteo.com](https://open-meteo.com/) | [CC BY 4.0](https://open-meteo.com/en/licence) |
| Kaart (Android) | © [OpenStreetMap](https://www.openstreetmap.org/copyright)-bijdragers | ODbL |
| Kaart (iOS) | Apple Kaarten (MapKit) | voorwaarden van Apple |

De apps tonen deze vermeldingen met links onderaan de instellingen en waar de gegevens gebruikt worden. Zon en maan worden zelf berekend uit de datum en de plek. Lettertype op de schermen: Montserrat (SIL Open Font License).

## Privacy

Er worden geen persoonsgegevens verzameld. Je locatie blijft op je toestel en wordt alleen gebruikt om het dichtstbijzijnde meetpunt te kiezen. Zie [PRIVACY.md](PRIVACY.md).

## Maker en licentie

Gemaakt door **Marc Elvery**, met Claude (Claude Opus 5.5, Anthropic).

[GPL-3.0](LICENSE): je mag het vrij gebruiken en aanpassen, zolang afgeleide versies ook onder GPL-3.0 open source blijven. Vragen of ideeën? Maak een [issue](https://github.com/doc-nl/waterstand-esp32/issues) aan.

Dit project is niet verbonden aan Rijkswaterstaat, Waveshare, Apple of Google.

---

## English

**Waterstand** shows the current water level at the nearest Rijkswaterstaat (Dutch water authority) gauge, with a graph of the measured level, the forecast and the astronomical tide. It runs on three platforms:

- **ESP32 touch displays** from Waveshare (round 2.8C, wide 4.3B, small C5), as an always-on water level clock. Firmware in the repository root (PlatformIO, Arduino, LVGL 8); see [docs/schermen.md](docs/schermen.md).
- **iOS** (iPhone and iPad, iOS 17+), SwiftUI, in [`ios/`](ios/). Build with Xcode.
- **Android** (8.0+), plain Java without libraries, in [`android/`](android/). Build with Android Studio or `build.sh`.

All three show the level with its trend, surge, the next high and low water (including the double low water, *agger*), moon phase with spring/neap tide, Rijkswaterstaat warning levels, night mode, water temperature and Rhine/Meuse discharge, for the same 323 Dutch gauges (13 of them at sea, relative to MSL). The apps add German (PEGELONLINE, BSH) and Belgian (HIC) gauges, a map, home screen widgets, a 4-week tidal range chart, zooming out to 4 days, and a test version of a current planner for boating between Dordrecht and the Kil. The displays keep a 1–24 hour window and Dutch gauges only. See the [feature table](#functies-per-platform) above.

**Data:** source: Rijkswaterstaat (open data, no account or API key; see [About water data](https://rijkswaterstaatdata.nl/onze-data/waterdata/), Dutch). Germany: PEGELONLINE/WSV (DL-DE Zero 2.0) and BSH (CC BY 4.0). Belgium: Hydrological Information Centre, Flanders Hydraulics. Wind: [weather data by Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0). Map on Android: © OpenStreetMap contributors.

Made by Marc Elvery, with Claude (Claude Opus 5.5, Anthropic). No personal data is collected ([privacy policy](PRIVACY.md)). Not affiliated with Rijkswaterstaat, Waveshare, Apple or Google. License: GPL-3.0.
