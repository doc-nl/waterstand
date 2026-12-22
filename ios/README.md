# Waterstand voor iPhone en iPad

*[Terug naar het overzicht](../README.md) · [English](README.en.md)*

De waterstand van het dichtstbijzijnde meetpunt van Rijkswaterstaat, met een grafiek van de
meting, de verwachting en het astronomisch getij. Dezelfde functies als de Android-app
(`android/`) en hetzelfde ontwerp als de ESP32-schermen, in Swift en SwiftUI. Versie 4.3
(build 34), iOS 17 en nieuwer, voor iPhone en iPad. Wat de app meer heeft dan de schermen,
staat in de [functietabel](../README.md#functies-per-platform).

![De app met Hoek van Holland](../docs/iphone.png) ![Zon en maan](../docs/iphone_maan.png)

Gemaakt door Marc Elvery, met Claude (Claude Opus 5.5 en 5.6, Anthropic). Vrije software onder de
GPL-3.0-licentie. Bron: Rijkswaterstaat (Waterwebservices, Waterinfo en voor de stromingplanner RWSOS), open data zonder
account of sleutel; zie [Over waterdata](https://rijkswaterstaatdata.nl/onze-data/waterdata/). Duitsland: PEGELONLINE (DL-DE Zero 2.0)
en BSH (CC BY 4.0); België: HIC. ALAT: Dienst der Hydrografie. Wind bij het meetpunt en in de stromingplanner:
[weerdata door Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0). Meer in [Bronnen](../README.md#bronnen).

De app staat nog niet in de App Store ([concepttekst](appstore/vermelding.md)); je bouwt hem zelf met Xcode (zie hieronder).

## Wat de app doet

**Hoofdscherm**

- Kiest automatisch het dichtstbijzijnde meetpunt (locatie alleen "bij gebruik"), of een vast
  meetpunt uit de lijst (op afstand of op naam, met zoeken) of op de kaart. 170 meetpunten met
  verwachting, getij of op zee; met de schakelaar "Meetpunten met alleen een meting" 323. Op zee (12 platforms
  en meetpalen op de Noordzee, en Kralendijk op Bonaire) in cm MSL.
- Groot getal met trend (cm per uur), legenda met verwachting, astronomisch getij en opzet.
- Grafiek: tik op een tijdstip of sleep met één vinger de cursorlijn; het grote getal en de legenda volgen dan de
  cursor, in de kleur van de lijn. Knijp en schuif met twee vingers (tot 48 uur terug en
  vooruit, helemaal uitgezoomd 4 dagen in beeld). Dubbeltik of de knop "↺ Nu" brengt je terug.
  Lang drukken = instellingen.
- Hoog- en laagwater met agger (alleen bij meetpunten met getij), maan met springtij/doodtij.
- Onder hoog- en laagwater de watertemperatuur, de wind bij het meetpunt (Beaufort, richting,
  stoten) en de afvoer van Rijn en Maas; elk apart aan of uit. Tik erop voor details.
- Vegen over naam of getal = volgend meetpunt. Lange naam: tik en hij schuift een keer door.
- De laatste gegevens per meetpunt worden bewaard, zodat de grafiek bij openen en vegen meteen
  staat, ook zonder internet. Oude gegevens krijgen een gele regel met datum en leeftijd.

**Kalender, zon en maan**

- Getijkalender (kalenderknop onderaan): laag- en hoogwater, getijverschil, maanfasen en springtij (S) en
  doodtij (D) voor elke dag tot en met 2027, met een dagkaart en de getijlijn van een dag.
- Zon en maan (tik op de maan): op- en ondergang, burgerlijke en nautische schemering,
  getijklok en het getijverschil voor de komende vier weken.

**Alarm en meldingen**

- Alarm (Uit / RWS / Eigen): de grenzen van Rijkswaterstaat of een eigen niveau. Voorbij een
  grens kleurt het vlak tussen lijn en grens, en de statusregel zegt wanneer.
- Melding bij grens: een pushmelding als de meting of de verwachting voorbij een grens gaat, op het moment
  zelf of tot 3 uur van tevoren, ook als de app dicht is. Zonder server: de app plant de meldingen
  zelf in en ververst af en toe op de achtergrond. Vertrouw er dus niet blind op.

**Op het water**

- Hoogte t.o.v. ALAT (het vlak van de zeekaart) bij 77 meetpunten, ook in de getijkalender en de widgets. Vul de
  kaartdiepte in en je ziet de echte waterdiepte. Tot op ongeveer 30 cm nauwkeurig.
- Stromingplanner (test, bootje onderaan): wanneer vertrekken tussen Dordrecht en de Kil, met
  de stroomverwachting van RWSOS en wind van Open-Meteo. Nog een testfunctie: controleer altijd zelf.

**Buiten de app**

- Widgets voor het beginscherm: klein met de waterstand, klein met een grafiekje, en breed met
  grafiek en hoog- en laagwater. Per widget een eigen meetpunt en een eigen aantal uren terug en vooruit.
- Siri: "Wat is de waterstand", "Wanneer is het hoogwater volgens Waterstand" en hetzelfde voor
  laagwater. Of maak in de Opdrachten-app een eigen zin.

**België en Duitsland** (aan te zetten bij Landen in de instellingen)

- Duitse meetpunten (PEGELONLINE van de WSV): stand op de peilschaal (cm pegel); verwachting bij ruim
  40 punten aan Rijn, Elbe, Oder en Donau. Aan de Noordzeekust en langs Elbe, Weser en Ems
  astronomisch getij en verwachting van het BSH. Van een land dat uit staat wordt niets opgehaald.
- Belgische getijpunten (HIC, Waterbouwkundig Laboratorium): 27 punten aan kust en Zeeschelde met
  meting, verwachting en astronomisch getij in cm TAW. Het HIC staat geautomatiseerd gebruik
  zonder token alleen beperkt toe; voor een publieke versie is een token nodig.

**Weergave en uitleg**

- Nederlands en Engels (Auto volgt de taal van je telefoon).
- Nachtmodus (Uit / Aan / Auto), scherm aan laten, staand en liggend.
- Toegankelijkheid: VoiceOver leest ook de grafiek voor (met Audio Graphs), Stembediening werkt op naam,
  de tekst volgt de Tekstgrootte (op enkele schermen beperkt), Verminder beweging wordt gevolgd en
  de lijnen verschillen ook zonder kleur.
- Informatiepagina (i-knop onderaan) met een handleiding en uitleg over het getij.
- Instellingen met versie, maker, licentie, bronvermelding (met links) en "Wat is er nieuw".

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
stromingplanner) heeft unit tests die op de Mac draaien, zonder simulator en zonder internet (het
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

Compileert de logica (alles zonder SwiftUI/UIKit) samen met `Tests/main.swift` en test die met dezelfde echte antwoorden van Rijkswaterstaat als de firmware en de Android-app, plus de rekenregels van de stromingplanner. Er is geen simulator voor nodig. Nieuwe logica-bestanden (zonder SwiftUI/UIKit) gaan vanzelf mee.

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
| `Extra.swift`, `ExtraView.swift`, `TempStations.swift` | Watertemperatuur en afvoer van Rijkswaterstaat |
| `InfoView.swift` | Informatiepagina met handleiding en uitleg over het getij |
| `GetijKalender.swift`, `GetijKalenderView.swift` | Getijkalender: gegevens per maand en het scherm |
| `Alat.swift`, `Alat+Model.swift`, `AppModel+Alat.swift` | Omrekening van NAP naar ALAT per meetpunt (`Alat.swift` komt uit `tools/genereer_alat.py`) en de waterdiepte |
| `Melding.swift`, `Meldingen.swift`, `AppModel+Melding.swift` | Melding bij grens: wanneer, inplannen en verversen op de achtergrond |
| `Wind.swift` | Wind bij het meetpunt (Open-Meteo) |
| `Spraak.swift` | Vragen aan Siri (App Intents) |
| `Taal.swift`, `Taal+EN.swift` | Taalkeuze en de Engelse teksten (gegenereerd uit `vertalingen/en.txt`) |
| `Toegankelijkheid.swift`, `Sluitknop.swift`, `Plek.swift` | Tekstgrootte en voorlezen, het sluitkruisje, de laatst bekende plek (buiten de reservekopie) |
| `Vaarplanner.swift`, `VaarplannerData.swift`, `VaarplannerView.swift` | Stromingplanner (test): rekenmodel, gegevens (RWSOS, Rijkswaterstaat, Open-Meteo) en scherm |
| `ios/WaterstandWidget/` (aparte map) | De widgets (WidgetKit) |

De meetpuntenlijst komt uit de Android-app:

```sh
python3 ios/tools/genereer_stations.py   # leest android/.../Stations.java
python3 ios/tools/maak_icoon.py          # app-icoon (zelfde tekening als op Android)
```

Nieuwe versie: `MARKETING_VERSION` en `CURRENT_PROJECT_VERSION` in het project ophogen en
`Changelog.swift` aanvullen. Nieuwe functie: ook `InfoView.swift`, `vertalingen/en.txt` (daarna
`python3 tools/vertalingen.py`), de README's en de [App Store-vermelding](appstore/vermelding.md) in beide talen bijwerken.
