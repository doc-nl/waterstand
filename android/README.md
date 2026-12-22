# Waterstand voor Android

*[Terug naar het overzicht](../README.md) · [English](README.en.md)*

Android-app met de actuele waterstand van het dichtstbijzijnde meetpunt van Rijkswaterstaat, met een grafiek van meting, verwachting en astronomisch getij. Dezelfde functies als de iOS-app (behalve Siri en Audio Graphs) en hetzelfde ontwerp als de ESP32-schermen. Versie 5.0 (versiecode 41), Android 8.0 en nieuwer. Wat de app meer heeft dan de schermen, staat in de [functietabel](../README.md#functies-per-platform).

![Hoek van Holland](docs/scherm.png) ![Zon en maan](docs/zon_en_maan.png)

*Schermafdrukken uit een eerdere versie, met echte gegevens van Rijkswaterstaat (Hoek van Holland, 2 december 2026).*

Gemaakt door Marc Elvery, met Claude (Claude Opus 5.5 en 5.6, Anthropic). Licentie: [GPL-3.0](../LICENSE).

## Installeren

De app staat nog niet openbaar in Google Play: hij wordt eerst getest via een testspoor (zie [PLAY.md](PLAY.md)). Tot die tijd bouw je hem zelf (zie *Zelf bouwen*) en zet je de `.apk` op je telefoon:

1. Zet het bestand op je telefoon (bijvoorbeeld via de computer of een cloudmap) en tik erop.
2. Android vraagt of je apps van deze bron wilt toestaan: zet dat aan voor je bestandsbeheerder en ga terug.
3. Tik op **Installeren**. Play Protect kan waarschuwen dat de app onbekend is. Dat klopt: hij komt niet uit de Play Store. Kies **Toch installeren**.
4. Open **Waterstand** en sta locatie toe (bij benadering is genoeg). Zonder locatie kies je zelf een meetpunt.

De app gebruikt internet en vraagt (bij benadering) je locatie en, alleen als je Melding bij grens aanzet, toestemming voor meldingen. Hij stuurt je locatie nergens naartoe ([privacy](../PRIVACY.md)). Een nieuwe versie installeer je op dezelfde manier, met dezelfde sleutel ondertekend; je instellingen blijven bewaard.

## Wat het doet

- Kiest het dichtstbijzijnde meetpunt bij je locatie, of een meetpunt dat je zelf kiest: uit de lijst (op afstand of naam, met zoeken) of op de kaart. Standaard de 170 meetpunten met een verwachting, astronomisch getij of op zee; met de schakelaar **Meetpunten met alleen een meting** alle 323 (ook op meren, rivieren en kanalen). Op zee (12 platforms en meetpalen op de Noordzee en Kralendijk op Bonaire) is het cm MSL.
- **Duitsland en België** (schakelaars bij Landen): Duitse meetpunten van PEGELONLINE (cm pegel), met getij en verwachting van het BSH aan de kust; Belgische getijpunten van het HIC (cm TAW).
- Groot getal met trend (cm per uur), de verwachting en het astronomisch getij van nu, en de **opzet**.
- Grafiek met **meting** (blauw), **verwachting** (koraalrood) en **astronomisch getij** (grijs, gestippeld). Rechts van de stippellijn is de toekomst.
- Eerstvolgend **hoogwater** en **laagwater** bij meetpunten met getij, met een **agger** (dubbel laagwater) als die er is.
- **Maan** met verlicht percentage en springtij/doodtij. Tik erop voor zon en maan op/onder, schemering, een getijklok en het getijverschil voor de komende vier weken.
- **Getijkalender** (kalenderknop onderaan): laag- en hoogwater, getijverschil, maanfasen en springtij (S) en doodtij (D) voor elke dag tot en met 2027, met een dagkaart en de getijlijn van een dag.
- **Watertemperatuur**, **wind** bij het meetpunt (Beaufort, richting, stoten) en **afvoer** van Rijn en Maas onder hoog- en laagwater; elk apart aan of uit.
- **Alarm** (Uit / RWS / Eigen): standaard de grenswaarden van Rijkswaterstaat voor het meetpunt (verlaagd, licht verhoogd, verhoogd, hoogwater, extreem). Haalt de meting of verwachting zo'n grens, dan kleurt het vlak en staat in de statusregel wanneer, bijvoorbeeld "21:00 · Verlaagde waterstand om zo 18:20".
- **Melding bij grens**: een pushmelding als de meting of de verwachting voorbij een grens gaat, op het moment zelf of tot 3 uur van tevoren, ook als de app dicht is. Zonder server: de app plant de meldingen zelf in en ververst af en toe op de achtergrond, dus vertrouw er niet blind op.
- **Hoogte t.o.v. ALAT** (het vlak van de zeekaart) bij 77 meetpunten, ook in de getijkalender en de widgets. Vul de kaartdiepte in en je ziet de echte waterdiepte. Tot op ongeveer 30 cm nauwkeurig.
- **Widgets** voor het beginscherm: het getal met hoog- en laagwater, een kleine grafiek en een brede grafiek. Elke widget krijgt een eigen meetpunt en een eigen aantal uren terug en vooruit; tik erop om de app op dat meetpunt te openen.
- **Stromingplanner (test)** (bootje onderaan): wanneer je het best tussen Dordrecht en de Kil vaart, met de stroming mee. Kies vertrekken of aankomen om, je vaarsnelheid en de hoogte van je boot (voor de brug). Stroming van RWSOS, wind van Open-Meteo. Nog een testfunctie: controleer altijd zelf.
- **Nachtmodus** (Uit / Aan / Auto): alles rood en gedimd; Auto volgt het donkere thema van je telefoon.
- **Nederlands en Engels**; Auto volgt de taal van je telefoon.
- **Toegankelijkheid**: TalkBack leest ook de grafiek voor, de tekst volgt de lettergrootte van je telefoon en de lijnen verschillen ook zonder kleur.
- **Informatie** (i-knop): handleiding en uitleg over het getij.
- Levert Rijkswaterstaat voor een getijstation geen astronomisch getij, dan komt dat van het dichtstbijzijnde meetpunt binnen 15 km dat het wel heeft; dat staat onder de legenda.
- Ververst elke 5 minuten zolang de app open is; de laatste gegevens worden bewaard, zodat de grafiek bij openen meteen staat. Gegevens ouder dan 25 minuten worden geel gemeld.
- Liggend staan de gegevens links en de grafiek rechts.

## Bediening

- **Tik op een tijdstip** in de grafiek, of **sleep met één vinger**: de cursorlijn loopt mee, en het grote getal en de legenda horen bij dat tijdstip. Onder de grafiek staat hoe ver hij reikt ("−12 uur", "+1,5 dag").
- **Twee vingers**: knijp om traploos te zoomen en beweeg samen opzij om te schuiven (tot 48 uur terug en vooruit, helemaal uitgezoomd 4 dagen in beeld). **Dubbeltik**, of tik op "↺ Nu", om terug te gaan naar nu.
- **Veeg over de naam of het getal** voor het volgende (naar links) of vorige meetpunt op afstand.
- **Lang drukken op de grafiek** of het **tandwiel**: instellingen (venster tot 48 uur terug en vooruit, alarm en melding, ALAT en kaartdiepte, temperatuur, afvoer en wind, landen, nachtmodus, taal, scherm aan laten, versie, bronnen en "Wat is er nieuw").
- **Tik op de statusregel, of druk lang op de naam**: meetpunt kiezen. **Automatisch** kiest steeds het dichtstbijzijnde.
- **Tik op de naam**: past een lange naam niet, dan schuift hij één keer door.
- **Tik op de maan**: zon en maan. **Tik op de regel met temperatuur, wind en afvoer**: details.
- **Knoppen onderaan**: verversen, stromingplanner, getijkalender, informatie en instellingen.

![Instellingen](docs/instellingen.png) ![Dordrecht, 12 uur terug en vooruit](docs/dordrecht.png)

![Liggend](docs/liggend.png)

## Hoe het werkt

De app gebruikt dezelfde aanpak als de firmware en de iOS-app, in Java, zonder bibliotheken buiten Android zelf:

| Bestand | Wat |
|---|---|
| `Rws.java` | Ophalen bij Rijkswaterstaat: de eerste keer meting, verwachting en astronomisch getij in één verzoek, daarna alleen het nieuwe stuk |
| `Pegel.java`, `Bsh.java`, `Hic.java` | Duitse (PEGELONLINE, BSH) en Belgische (HIC) meetpunten |
| `Extra.java` | Watertemperatuur en afvoer |
| `WaterData.java` | Raster van 10 minuten, hoog- en laagwater, agger, maanfase, springtij, grenzen (zelfde logica als `src/waterdata.cpp`) |
| `Astro.java`, `GetijMaand.java` | Op- en ondergang en schemering; getijverschil per dag |
| `Stations.java`, `Grenzen.java` | Meetpunten en alarmgrenzen (gemaakt met `tools/genereer_stations.py` en `tools/genereer_grenzen.py`) |
| `Cache.java` | Laatste gegevens per meetpunt |
| `MainActivity.java`, `ChartView.java`, `MoonView.java`, `TideClockView.java`, `RangeBarsView.java`, `StationMapView.java`, `InfoView.java` | Schermen, met dezelfde kleuren en opbouw als de schermen en iOS |
| `WaterWidget.java`, `WidgetRender.java`, `WidgetConfigActivity.java` | De widgets |
| `Vaarplanner.java`, `PlannerScreen.java` | Stromingplanner (test) |
| `GetijKalender.java`, `KalenderScreen.java` | Getijkalender: gegevens per maand en het scherm |
| `Alat.java`, `AlatTabel.java` | Omrekening van NAP naar ALAT per meetpunt en de waterdiepte |
| `Melding.java` | Melding bij grens: inplannen en verversen op de achtergrond |
| `Wind.java` | Wind bij het meetpunt (Open-Meteo) |
| `L.java`, `Taal.java`, `TaalEN.java` | Taalkeuze en de Engelse teksten (`TaalEN.java` komt uit `vertalingen/en.txt`) |
| `Theme.java`, `Sluitknop.java`, `Plek.java` | Kleuren en lijnstijlen, het sluitkruisje, de laatst bekende plek (buiten de reservekopie) |
| `Changelog.java` | "Wat is er nieuw": bij elke versie aanvullen |

Welke gegevens elk Nederlands meetpunt heeft, staat in [docs/meetpunten.md](docs/meetpunten.md) (stand 4 december 2026).

## Zelf bouwen

### Met Android Studio

Open de map `android/` in Android Studio en klik op **Run**. Android Studio gebruikt `app/build.gradle` en de Gradle-wrapper. Een debug-build wordt met de debug-sleutel van je eigen Android Studio ondertekend; installeer je die over de release-versie heen, dan moet je de app eerst verwijderen.

### Zonder Android Studio (zo worden de .apk en .aab gebouwd)

`build.sh` bouwt de .apk met losse tools, zonder Gradle. Op Ubuntu of Debian:

```sh
sudo apt install openjdk-17-jdk android-sdk-build-tools dalvik-exchange apksigner zipalign
ANDROID_JAR=~/Android/Sdk/platforms/android-36/android.jar ./build.sh
```

De `aapt2` uit Ubuntu (versie 29) kan `android-36/android.jar` niet lezen; zet dan ook `RES_JAR` naar `platforms/android-33/android.jar`. Zonder `KEYSTORE` maakt het script een eigen sleutel in `build/`. Een app bundle voor Google Play maak je met `./build.sh aab`; zie [PLAY.md](PLAY.md).

### Tests

```sh
./build.sh test
```

Dit test de logica op de pc met dezelfde echte antwoorden van Rijkswaterstaat als de firmware (`test/fixtures/`): het hoog- en laagwater met agger bij Hoek van Holland, het laagwater met vlakke bodem bij Dordrecht, maanfase en zon en maan op/onder.

## Aannames en beperkingen

- De app ververst elke 5 minuten als hij open is. Widgets en meldingen verversen op de achtergrond wanneer Android dat toestaat; in de batterijbesparing kan dat later zijn.
- De app vraagt alleen je globale locatie. De afstand tot het meetpunt kan daardoor een paar kilometer afwijken.

## Bron

**Bron: Rijkswaterstaat.** Metingen, verwachtingen, astronomisch getij, watertemperatuur, afvoer en meetpunten komen uit de Waterwebservices van Rijkswaterstaat, de alarmgrenzen uit [Waterinfo](https://waterinfo.rws.nl/), de stroomverwachting voor de stromingplanner uit [RWSOS](https://rwsos.rws.nl/viewer/map/rmm/stroming). Rijkswaterstaat stelt deze gegevens beschikbaar als open data, zonder account of sleutel; zie [Over waterdata](https://rijkswaterstaatdata.nl/onze-data/waterdata/) en [Open data bij Rijkswaterstaat](https://www.rijkswaterstaat.nl/zakelijk/open-data). Duitsland: PEGELONLINE van de WSV (DL-DE Zero 2.0) en het BSH (CC BY 4.0). België: Hydrologisch Informatiecentrum van het Waterbouwkundig Laboratorium. Wind: [weerdata door Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0). ALAT: Dienst der Hydrografie. Kaart: © OpenStreetMap-bijdragers. Onderaan de instellingen staat dezelfde bronvermelding met links. Meer in [Bronnen](../README.md#bronnen).

Niet verbonden aan Rijkswaterstaat; kijk voor officiële informatie op Waterinfo. Licentie: [GPL-3.0](../LICENSE).

---

## English

The full English version of this page is in [README.en.md](README.en.md).
