# Waterstand voor iPhone en iPad

De waterstand van het dichtstbijzijnde meetpunt van Rijkswaterstaat, met een grafiek van de
meting, de verwachting en het astronomisch getij. Dezelfde app als die voor Android
(`android/`, versie 1.8) en hetzelfde ontwerp als het ronde ESP32-scherm, nu in Swift en SwiftUI.

Gemaakt door Marc Elvery, met Claude (Claude Opus 5.5, Anthropic). Vrije software onder de
GPL-3.0-licentie. Bron: Rijkswaterstaat (Waterwebservices, Waterinfo en voor de vaarplanner RWSOS), open data zonder
account of sleutel; zie [Over waterdata](https://rijkswaterstaatdata.nl/onze-data/waterdata/). Wind in de vaarplanner:
[weerdata door Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0). Meer in [Bronnen](../README.md#bronnen).

## Wat de app doet

- Kiest automatisch het dichtstbijzijnde meetpunt (locatie alleen "bij gebruik"), of een vast
  meetpunt uit de lijst (op afstand of op naam, met zoeken). 155 meetpunten met verwachting of
  getij; met de schakelaar "Meetpunten met alleen een meting" 307.
- Groot getal met trend (cm per uur), legenda met verwachting, astronomisch getij en opzet.
- Grafiek: knijp om te zoomen (1 tot 48 uur), sleep om terug of vooruit te kijken. Het grote
  getal en de legenda volgen dan de cursorlijn. Dubbeltik of de knop "↺ nu" brengt je terug.
  Tik = volgende vaste stand (3, 6, 12, 24 uur), lang drukken = instellingen.
- Hoog- en laagwater met agger, alarmgrenzen van Rijkswaterstaat of een eigen niveau, maan,
  springtij/doodtij, zon- en maantijden (tik op de maan).
- Duitse meetpunten (PEGELONLINE van de WSV, licentie DL-DE Zero 2.0): zet Duitsland aan bij
  Landen in de instellingen. Stand op de peilschaal (cm pegel); verwachting bij ruim 40 punten
  aan Rijn, Elbe, Oder en Donau. Aan de Noordzeekust en langs Elbe, Weser en Ems astronomisch
  getij en verwachting van het BSH (CC BY 4.0, vanaf vandaag 9:00). Van een land dat uit staat
  wordt niets opgehaald.
- Belgische getijpunten (HIC, Waterbouwkundig Laboratorium): 27 punten aan kust en Zeeschelde met
  meting, verwachting en astronomisch getij in cm TAW. Het HIC staat geautomatiseerd gebruik
  zonder token alleen beperkt toe; voor een publieke versie is een token nodig.
- Meetpunt kiezen op de kaart (knop rechtsboven in de meetpuntenlijst).
- Lange meetpuntnaam: tik en hij schuift een keer door. Lang drukken op de naam: meetpunt kiezen.
- Instellingen met versie, maker, licentie, bronvermelding (met links naar Rijkswaterstaat en Open-Meteo) en "Wat is er nieuw".

## Bouwen en starten in de simulator

Nodig: een Mac met Xcode 16 of nieuwer. Voor de simulator is geen Apple Developer-account nodig.

1. Open `ios/Waterstand.xcodeproj` in Xcode.
2. Kies bovenin een simulator (bijvoorbeeld iPhone 16) en druk op ▶︎ (Run).
3. Sta de locatie toe. Een simulator staat standaard in Cupertino; kies in de simulator
   *Features → Location → Custom Location…* en vul bijvoorbeeld 51.81 / 4.67 in (Dordrecht).

Of vanaf de opdrachtregel:

```sh
cd ios
xcodebuild -project Waterstand.xcodeproj -scheme Waterstand \
  -destination 'platform=iOS Simulator,name=iPhone 16' -derivedDataPath build build
xcrun simctl boot "iPhone 16"; open -a Simulator
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Waterstand.app
xcrun simctl location booted set 51.81,4.67
xcrun simctl launch booted io.github.docnl.waterstand
```

Op een eigen iPhone zetten kan ook met een gratis Apple-ID: kies in Xcode bij *Signing &
Capabilities* je eigen team. De app werkt dan 7 dagen; daarna opnieuw installeren vanuit Xcode.

## Unit tests

De logica (raster, ophalen bij Rijkswaterstaat, cache, temperatuur en afvoer, meetpunten,
vaarplanner) heeft unit tests die op de Mac draaien, zonder simulator en zonder internet (het
netwerk wordt nagebootst):

```sh
cd ios
swift test
```

Of open `ios/Package.swift` in Xcode en druk op ⌘U. Het pakket compileert alleen de bestanden
zonder SwiftUI/UIKit opnieuw; het Xcode-project zelf blijft ongewijzigd. Een nieuw schermbestand
zet je in `Package.swift` bij `exclude`. De tests staan in `ios/WaterstandTests/` en gebruiken
dezelfde fixtures als de firmware (`test/fixtures/` in de hoofdmap van de repo).

Snelheid meten in de simulator: de app logt elke verversing ("3 verzoeken, 410 kB, 501 ms" en
"extra: 244 ms"):

```sh
xcrun simctl spawn booted log stream --level info --predicate 'subsystem == "io.github.docnl.waterstand"'
```

Daarnaast een snelle losse testset die ook op GitHub draait (zonder SwiftPM):

```sh
cd ios && ./test.sh
```

Compileert de logica (alles zonder SwiftUI/UIKit) samen met `Tests/main.swift` en test die met dezelfde echte antwoorden van Rijkswaterstaat als de firmware en de Android-app, plus de rekenregels van de vaarplanner. Er is geen simulator voor nodig. Nieuwe logica-bestanden (zonder SwiftUI/UIKit) gaan vanzelf mee.

## Opbouw

| Bestand | Wat |
|---|---|
| `WaterData.swift` | Raster van 10 minuten, hoog- en laagwater, agger, grenzen, maan (zelfde logica als `WaterData.java` en de firmware) |
| `Rws.swift` | Ophalen bij Rijkswaterstaat (drie reeksen tegelijk; bij verversen alleen het nieuwe stuk), met vervanging van ontbrekende reeksen door een buur binnen 15 km |
| `Pegel.swift` | Duitse meetpunten en waterstanden via PEGELONLINE (lijst hooguit eens per week, reeksen op het raster van 10 minuten gezet) |
| `Hic.swift` | Belgische getijpunten via het HIC (meting, verwachting en astronomisch getij in één verzoek, cm TAW) |
| `Bsh.swift` | Astronomisch getij en kustverwachting voor Duitse meetpunten van het BSH (CC BY 4.0) |
| `StationMapView.swift` | Kaart om een meetpunt te kiezen (MapKit, spelden samengevoegd bij uitzoomen) |
| `Cache.swift` | Laatste gegevens per meetpunt op schijf, zodat de grafiek bij starten en vegen meteen staat |
| `Stations.swift` | De meetpunten (gegenereerd, niet met de hand aanpassen) |
| `AppModel.swift` | Toestand, locatie, verversen elke 5 minuten, instellingen, venster van de grafiek |
| `ChartView.swift` | De grafiek en de gebaren |
| `ContentView.swift` | Hoofdscherm (staand en liggend) |
| `SettingsView.swift`, `StationPickerView.swift`, `MoonScreen.swift` | Instellingen, meetpunt kiezen, zon en maan (met schemering en getijverschil) |
| `Astro.swift`, `GetijMaand.swift` | Op- en ondergang en schemering; getijverschil per dag en springtij/doodtij uit een maand astronomisch getij |
| `Changelog.swift` | "Wat is er nieuw": bij elke versie aanvullen |

De meetpuntenlijst komt uit de Android-app:

```sh
python3 ios/tools/genereer_stations.py   # leest android/.../Stations.java
python3 ios/tools/maak_icoon.py          # app-icoon (zelfde tekening als op Android)
```

Nieuwe versie: `MARKETING_VERSION` en `CURRENT_PROJECT_VERSION` in het project ophogen en
`Changelog.swift` aanvullen.
