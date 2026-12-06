# Waterstand voor Android

*[English below](#english)*

Android-app die hetzelfde laat zien als het ronde ESP32-scherm: de actuele waterstand van het dichtstbijzijnde meetpunt van Rijkswaterstaat, met een grafiek van meting, verwachting en astronomisch getij.

![Hoek van Holland](docs/scherm.png) ![Zon en maan](docs/zon_en_maan.png)

*Schermafdrukken uit de test met echte gegevens van Rijkswaterstaat (Hoek van Holland, 2 december 2026).*

## Installeren

1. Download `waterstand-2.0.apk` van de [releases](../../releases) op je telefoon (of zet het bestand er via de computer op).
2. Tik op het bestand. Android vraagt of je apps van deze bron wilt toestaan: zet dat aan voor je browser of bestandsbeheerder en ga terug.
3. Tik op **Installeren**. Play Protect kan waarschuwen dat de app onbekend is. Dat klopt: hij komt niet uit de Play Store. Kies **Toch installeren**.
4. Open **Waterstand** en sta locatie toe (bij benadering is genoeg). Zonder locatie kies je zelf een meetpunt.

Werkt op Android 8.0 en nieuwer. De app vraagt alleen internet en (bij benadering) je locatie, en stuurt niets naar iemand anders dan Rijkswaterstaat.

Een nieuwe versie installeer je op dezelfde manier; je instellingen blijven bewaard.

## Wat het doet

- Kiest het dichtstbijzijnde Rijkswaterstaat-meetpunt bij je locatie, of een meetpunt dat je zelf kiest (tik op de naam bovenaan). De lijst toont standaard de 155 meetpunten met een verwachting of astronomisch getij. Met de schakelaar **Meetpunten met alleen een meting** in de instellingen komen er 152 bij op meren, rivieren en kanalen (zoals Nijkerk, Nuldernauw), samen 307: alle meetpunten waar Rijkswaterstaat de waterhoogte t.o.v. NAP meet. Automatisch kiest de app een meetpunt met verwachting of getij; staat de schakelaar aan, dan mag het ook een meetpunt met alleen een meting zijn als dat duidelijk dichterbij ligt (meer dan 5 km).
- Toont de laatst gemeten waterstand in cm t.o.v. NAP, met hoe snel het water stijgt of daalt (cm per uur).
- Toont de verwachting en het astronomisch getij van nu, en de **opzet**: hoeveel de meting boven (of onder) het astronomisch getij ligt, bijvoorbeeld door wind.
- Grafiek met **meting** (blauw), **verwachting** (koraalrood) en **astronomisch getij** (grijs, gestippeld). Rechts van de stippellijn is de toekomst.
- Eerstvolgend **hoogwater** en **laagwater**, met een **agger** (dubbel laagwater) als die er is.
- **Maan** met verlicht percentage en springtij/doodtij. Tik erop voor zon en maan op/onder en een getijklok.
- **Alarm** (Uit / RWS / Eigen): standaard de vijf grenswaarden van Rijkswaterstaat voor het meetpunt (verlaagd, licht verhoogd, verhoogd, hoogwater, extreem). Lijnen verschijnen als ze binnen de grafiek vallen. Haalt de meting of verwachting zo'n grens, dan kleurt de lijn en staat in de statusregel wanneer, bijvoorbeeld "21:00 · Verlaagde waterstand om zo 18:20". Je kunt ook een eigen niveau kiezen of het uitzetten.
- **Nachtmodus** (Uit / Aan / Auto): alles rood en gedimd; Auto volgt het donkere thema van je telefoon.
- Levert Rijkswaterstaat voor een meetpunt geen astronomisch getij (zoals nu bij IJmuiden, noordersluis, west), dan komt dat van het dichtstbijzijnde meetpunt binnen 15 km dat het wel heeft; dat staat onder de legenda. Is er geen, dan blijft de lijn weg. Kiest de app automatisch een meetpunt zonder metingen, dan neemt hij het volgende meetpunt in de buurt.
- Ververst elke 5 minuten zolang de app open is. Gegevens ouder dan 25 minuten worden geel gemeld.
- Liggend staan de gegevens links en de grafiek rechts.

## Bediening

- **Sleep met één vinger** over de grafiek: de cursorlijn loopt mee (tot aan de randen), en het grote getal en de legenda horen bij dat tijdstip. De grafiek start op 12 uur terug en 12 uur vooruit; links en rechts eronder staat hoe ver hij reikt ("−12 uur", "+1,5 dag").
- **Twee vingers**: knijp om traploos te zoomen (1 tot 48 uur zichtbaar) en beweeg samen opzij om te schuiven (tot 48 uur terug en vooruit). **Dubbeltik**, of tik op de knop "↺ Nu", om terug te gaan naar nu. Een gewone tik doet niets.
- **Veeg over de naam of het getal** voor het volgende (naar links) of vorige meetpunt op afstand.
- **Lang drukken op de grafiek** of het **tandwiel**: instellingen. Daar stel je met − en + het aantal uren terug en vooruit in (1 tot 24), het alarm, en of het scherm aan moet blijven (handig als vaste waterstandsklok aan de lader).
- **Tik op de statusregel, of druk lang op de naam**: meetpunt kiezen, op afstand of op naam (knop onderaan de lijst). **Automatisch** kiest steeds het dichtstbijzijnde. Welke gegevens elk meetpunt heeft, staat in [docs/meetpunten.md](docs/meetpunten.md).
- **Tik op de naam**: past een lange naam niet, dan schuift hij één keer door zodat je de rest ziet. Past hij wel, dan kies je een meetpunt.
- **Tik op de maan**: zon en maan. Tik nog een keer (of terug) om terug te gaan.
- **Pijltje rond**: nu verversen.

![Instellingen](docs/instellingen.png) ![Dordrecht, 12 uur terug en vooruit](docs/dordrecht.png)

![Liggend](docs/liggend.png)

## Hoe het werkt

De app gebruikt dezelfde aanpak als de firmware, in Java overgezet:

| Firmware (C++) | App (Java) |
|---|---|
| `src/rws.cpp`, `rws_parse.h` | `Rws.java`: drie aanvragen (meting, verwachting, astronomisch) bij `ddapi20-waterwebservices.rijkswaterstaat.nl`, 24 uur terug tot 24 uur vooruit |
| `src/waterdata.cpp` | `WaterData.java`: raster van 10 minuten, hoog- en laagwater, agger, maanfase, springtij, grenzen |
| `src/astro.cpp` | `Astro.java`: op- en ondergang van zon en maan |
| `include/stations.h`, `grenzen.h` | `Stations.java`: 307 meetpunten met een gemeten waterhoogte, met grenswaarden (gemaakt met `tools/genereer_stations.py`) |
| `src/ui.cpp` | `MainActivity.java`, `ChartView.java`, `MoonView.java`, `TideClockView.java`: zelfde kleuren en opbouw |

Er is geen account of API-sleutel nodig. De app gebruikt geen bibliotheken buiten Android zelf en is ongeveer 50 kB groot.

## Zelf bouwen

### Met Android Studio

Open de map `android/` in Android Studio en klik op **Run**. Android Studio gebruikt `app/build.gradle` en de Gradle-wrapper. Een debug-build wordt met de debug-sleutel van je eigen Android Studio ondertekend; installeer je die over de release-versie heen, dan moet je de app eerst verwijderen.

### Zonder Android Studio (zo is de release gebouwd)

`build.sh` bouwt de .apk met losse tools, zonder Gradle. Op Ubuntu of Debian:

```sh
sudo apt install openjdk-17-jdk android-sdk-build-tools dalvik-exchange apksigner zipalign
ANDROID_JAR=~/Android/Sdk/platforms/android-35/android.jar ./build.sh
```

De `aapt2` uit Ubuntu (versie 29) kan `android-35/android.jar` niet lezen; zet dan ook `RES_JAR` naar `platforms/android-33/android.jar`. Zonder `KEYSTORE` maakt het script een eigen sleutel in `build/`.

### Tests

```sh
./build.sh test
```

Dit test de logica op de pc met dezelfde echte antwoorden van Rijkswaterstaat als de firmware (`test/fixtures/`): het hoog- en laagwater met agger bij Hoek van Holland, het laagwater met vlakke bodem bij Dordrecht, maanfase en zon en maan op/onder.

## Aannames en beperkingen

- De app ververst alleen als hij open is; er is (nog) geen widget of melding op de achtergrond.
- Locatie wordt bij het openen bepaald, via het netwerk als dat kan (snel en zuinig), anders via gps.
- Meetpunten zonder NAP-reeksen (bijvoorbeeld op meren) worden niet ondersteund, net als in de firmware.

## Bron

**Bron: Rijkswaterstaat.** Metingen, verwachtingen, astronomisch getij en meetpunten komen uit de Waterwebservices van Rijkswaterstaat, de alarmgrenzen uit [Waterinfo](https://waterinfo.rws.nl/). Rijkswaterstaat stelt deze gegevens beschikbaar als open data, zonder account of sleutel; zie [Over waterdata](https://rijkswaterstaatdata.nl/onze-data/waterdata/) en [Open data bij Rijkswaterstaat](https://www.rijkswaterstaat.nl/zakelijk/open-data). Onderaan de instellingen staat dezelfde bronvermelding; tik erop voor de pagina van Rijkswaterstaat. Meer in [Bronnen](../README.md#bronnen).

Niet verbonden aan Rijkswaterstaat; kijk voor officiële informatie op Waterinfo. Licentie: [GPL-3.0](../LICENSE).

---

## English

Android app showing the same as the round ESP32 display: the current water level at the nearest Rijkswaterstaat (Dutch water authority) gauge, with a graph of measured level, forecast and astronomical tide, the next high and low water (including the double low water, *agger*), surge, moon phase and spring/neap tide, and the Rijkswaterstaat warning levels.

**Install:** download the `.apk` from the releases on your phone, allow installing from that source, and open **Waterstand**. Android 8.0 or newer.

**Build:** open `android/` in Android Studio, or run `./build.sh` (no Gradle needed; see above). `./build.sh test` runs the logic tests on a PC with real Rijkswaterstaat responses.

Data source: Rijkswaterstaat (open data; see [About water data](https://rijkswaterstaatdata.nl/onze-data/waterdata/)). Not affiliated with Rijkswaterstaat. License: GPL-3.0.
