# Waterstand in Google Play

Bij versie 2026.12.1, bijgewerkt op 24 december 2026. De app staat in een gesloten **test** (zoals TestFlight bij iOS); openbaar pas
later. De teksten voor de vermelding staan hieronder in het Nederlands en het Engels.

## 1. De app bundle (.aab)

Google Play wil een ondertekende app bundle (`.aab`) met `targetSdk` 36 (Android 16, verplicht
voor nieuwe apps sinds 31 augustus 2026). De app voldoet daaraan sinds versie 2.7.

Twee manieren om hem te bouwen:

- **Zonder Android Studio** (zo zijn ook de .apk's gemaakt):
  `BUNDLETOOL=bundletool-all.jar KEYSTORE=... KEYSTORE_PASS=... ./build.sh aab` → `build/waterstand.aab`.
- **Met Android Studio**: zet `android/keystore.properties` (niet in git) met `storeFile`,
  `storePassword`, `keyAlias=waterstand` en `keyPassword`, en kies *Build → Generate Signed App
  Bundle*, of `./gradlew bundleRelease` → `app/build/outputs/bundle/release/app-release.aab`.

Bij elke nieuwe upload moet `versionCode` omhoog (in `app/build.gradle` én `build.sh`).

### Sleutel: Play App Signing

Kies bij de eerste upload **Play App Signing** met de door Google gemaakte app-sleutel. Onze eigen
sleutel (`waterstand-release.jks`) wordt dan de **uploadsleutel**: daarmee onderteken je elke
.aab. Raak je hem kwijt, dan kan Google een nieuwe uploadsleutel instellen. Let op: de app uit
Play is daarna met Googles sleutel ondertekend, dus een losse .apk (met onze sleutel) kan niet
over een Play-versie heen worden geïnstalleerd en andersom. Verwijder de losse versie eerst.

## 2. Testen zonder openbare release

| Spoor | Voor wie | Review | Opmerking |
|---|---|---|---|
| **Interne test** | tot 100 testers (Google-accounts of e-maillijst) | geen of snel | het TestFlight-gevoel; direct na upload beschikbaar |
| Gesloten test | lijst of Google-groep | ja | nodig vóór productie (zie hieronder) |
| Productie | iedereen | ja | pas later |

Persoonlijke ontwikkelaarsaccounts van na 13 november 2023 mogen pas naar productie na een
**gesloten test met minstens 12 testers die 14 dagen achter elkaar meedoen**. Begin daar dus op
tijd mee als de openbare release dichterbij komt.

## 3. Stappen in de Play Console (zelf, in de browser)

1. *App maken*: naam **Waterstand – getij in NL**, standaardtaal Nederlands, App, Gratis.
2. *Dashboard → App instellen*: vul in
   - Privacybeleid: https://doc-nl.github.io/waterstand/privacy.html
   - App-toegang: alle functies zonder inloggen
   - Advertenties: nee
   - Inhoudsclassificatie: vragenlijst, categorie *Hulpprogramma's/overig*; alles nee → PEGI 3
   - Doelgroep: 13–15, 16–17 en 18+; niet gericht op kinderen
   - Gegevensveiligheid: zie hieronder
   - Overheidsapp: nee. Financiële functies: geen. Gezondheid: geen. Nieuwsapp: nee.
3. *Testen → Interne test → Testers*: maak een lijst met e-mailadressen (Google-accounts).
4. *Nieuwe release* in het testspoor: Play App Signing accepteren (alleen de eerste keer), de nieuwste `.aab` uploaden,
   releasenotities (zie onder), *Opslaan → Controleren → Uitrol starten*.
5. Deel de testlink (*Testers → Link kopiëren*) met de testers. Zij accepteren in de browser en
   installeren de app dan gewoon uit de Play Store.

## 4. Gegevensveiligheid (Data safety)

- Verzamelt of deelt de app gebruikersgegevens? **Nee.** De locatie blijft op het toestel
  (Google telt alleen gegevens die het toestel verlaten). Instellingen staan alleen lokaal.
- Bij "Nee" vraagt Google niet verder naar versleuteling en verwijderen. (Alle verbindingen gaan via HTTPS en er is geen account.)
- Toestemmingen: globale locatie (dichtstbijzijnde meetpunt) en meldingen (alleen als je Melding bij grens aanzet).

## 5. Store-vermelding

Hoofdtaal Nederlands; voeg Engels (Verenigd Koninkrijk, en-GB) toe als vertaling. De getallen tussen haakjes zijn het aantal tekens.

### Nederlands

**Naam (max. 30):** Waterstand – getij in NL (24)

**Korte beschrijving (max. 80):** Waterstand, verwachting en getij van het meetpunt bij jou in de buurt. (70)

**Volledige beschrijving (max. 4000):** (3422)

```
Waterstand laat de actuele waterstand zien van het dichtstbijzijnde meetpunt van Rijkswaterstaat, met een duidelijke grafiek van de meting, de verwachting en het astronomisch getij. Handig voor zeilers, sloepvaarders, vissers, kanoërs, wadlopers en iedereen die bij het water woont of werkt.

IN ÉÉN OOGOPSLAG
• Groot getal met de waterstand in cm NAP en de trend (cm per uur)
• Eerstvolgend hoog- en laagwater, met tijden en hoogtes, ook bij dubbel laagwater (agger)
• Opzet: hoeveel hoger of lager het water staat dan het astronomisch getij

DE GRAFIEK
• Meting (blauw), verwachting (oranje) en astronomisch getij in één grafiek
• Tot 48 uur terug en 48 uur vooruit; zoom met twee vingers uit tot vier dagen
• Tik op een tijdstip of sleep de lijn: het grote getal en de legenda lopen mee
• Dubbeltik brengt je terug naar nu

GETIJKALENDER
• Hoog- en laagwater voor elke dag die je kiest, nu tot en met 2027
• Met getijverschil, maanfasen, springtij en doodtij voor jouw meetpunt

MEETPUNTEN
• Kiest automatisch het dichtstbijzijnde meetpunt, of kies zelf in een lijst of op de kaart
• Ruim 300 meetpunten van Rijkswaterstaat: kust, Waddenzee, Zeeland, rivieren, meren en de Noordzee
• Ook meetpunten in Duitsland en België, aan te zetten in de instellingen
• Veeg over de naam naar het volgende meetpunt in de buurt

ALARM EN MELDINGEN
• Grenzen van Rijkswaterstaat of een eigen grens
• Voorbij de grens kleurt de grafiek mee, zodat je direct ziet wanneer het water te hoog of te laag staat
• Pushmelding als het water een grens passeert, als je wilt tot 3 uur van tevoren

OP HET WATER
• Waterstand boven ALAT, het vlak van de zeekaart, bij 77 meetpunten
• Vul de kaartdiepte in en zie de echte waterdiepte op jouw locatie
• Wind bij het meetpunt in Beaufort, met richting en stoten
• Nachtmodus met rood licht, zodat je ogen aan het donker gewend blijven

ZON, MAAN EN RIVIER
• Zon- en maanopkomst en -ondergang, schemering en getijklok
• Maanfase en de eerstvolgende springtij- en doodtijdag
• Watertemperatuur in de buurt, en de afvoer van de Rijn bij Lobith en de Maas bij Megen

WIDGETS
• Drie widgets voor je beginscherm, elk met een eigen meetpunt
• Bij de widgets met grafiek kies je ook hoeveel uur je terug en vooruit kijkt
• De grafiek schuift vanzelf mee; tik erop om de app te openen

VOOR IEDEREEN
• Nederlands en Engels
• Werkt met TalkBack en grotere tekst
• De laatste gegevens blijven bewaard, dus de grafiek staat er ook zonder internet
• Handleiding en uitleg over eb, vloed, springtij en de agger in de app

PRIVACY
Geen account, geen reclame, geen tracking. Je locatie wordt alleen op je telefoon gebruikt om het dichtstbijzijnde meetpunt te kiezen en wordt nergens naartoe gestuurd.

VRIJE SOFTWARE
Waterstand is gemaakt door Marc Elvery, met hulp van Claude (Anthropic). De broncode is open (GPL-3.0): github.com/doc-nl/waterstand

BRONNEN
Waterstanden, verwachtingen en getij in Nederland: Rijkswaterstaat (rijkswaterstaatdata.nl). Duitsland: PEGELONLINE van de WSV (pegelonline.wsv.de) en BSH (bsh.de). België: Hydrologisch Informatiecentrum (waterinfo.vlaanderen.be). ALAT: Dienst der Hydrografie. Weerdata door Open-Meteo.com (CC BY 4.0). Kaart: © OpenStreetMap-bijdragers.
Dit is geen officiële app van Rijkswaterstaat of een andere overheid. Meldingen kunnen te laat komen en verwachtingen kunnen afwijken: gebruik voor navigatie en veiligheid altijd ook de officiële berichten en kaarten.
```

Zonder Belgische meetpunten veranderen in de beschrijving alleen deze twee regels:

- `• Ook meetpunten in Duitsland en België, aan te zetten in de instellingen` wordt
  `• Ook meetpunten in Duitsland, aan te zetten in de instellingen`
- onder BRONNEN vervalt `België: Hydrologisch Informatiecentrum (waterinfo.vlaanderen.be).`

**Releasenotities (max. 500):** (412)

```
Eerste versie:
• Waterstand van het dichtstbijzijnde meetpunt, met grafiek van meting, verwachting en astronomisch getij
• Hoog- en laagwater, ook bij een dubbel laagwater (agger)
• Getijkalender tot en met 2027, met springtij en doodtij
• Alarm bij een grens, ook als pushmelding
• Wind, watertemperatuur, rivierafvoer, zon en maan
• Hoogte t.o.v. ALAT en waterdiepte
• Widgets, nachtmodus, Nederlands en Engels
```

### Engels

**Name (max. 30):** Waterstand – Dutch tides (24)

**Short description (max. 80):** Dutch water levels, forecast and tides from the gauging station nearest to you. (79)

**Full description (max. 4000):** (3366)

```
Waterstand shows the current water level at the nearest Dutch gauging station, with a clear chart of the measured level, the forecast and the astronomical tide. Handy for sailors, boaters, anglers, canoeists, mudflat walkers and anyone who lives or works by the water in the Netherlands.

AT A GLANCE
• Big number with the water level in cm NAP (the Dutch reference level) and the trend (cm per hour)
• Next high and low water, with times and heights, including the Dutch double low water (agger)
• Surge: how much higher or lower the water is than the astronomical tide

THE CHART
• Measured (blue), forecast (orange) and astronomical tide in one chart
• Up to 48 hours back and 48 hours ahead; pinch out to see four days
• Tap a moment or drag the line: the big number and the legend follow
• Double-tap to return to now

TIDE CALENDAR
• High and low water for any day you choose, currently up to the end of 2027
• With tidal range, moon phases, spring tide and neap tide for your station

STATIONS
• Picks the nearest station automatically, or choose one from a list or on the map
• Over 300 Rijkswaterstaat stations: coast, Wadden Sea, Zeeland, rivers, lakes and the North Sea
• Stations in Germany and Belgium too: switch them on in the settings
• Swipe over the name for the next station nearby

ALARM AND NOTIFICATIONS
• Official Rijkswaterstaat thresholds or your own
• Beyond the threshold the chart changes colour, so you see straight away when the water is too high or too low
• Push notification when the water passes a threshold, up to 3 hours in advance if you like

ON THE WATER
• Water level above LAT (ALAT), the chart datum, at 77 stations
• Enter the chart depth and see the real water depth at your location
• Wind at the station in Beaufort, with direction and gusts
• Night mode with red light, so your eyes stay used to the dark

SUN, MOON AND RIVER
• Sun and moon rise and set, twilight and a tide clock
• Moon phase and the next spring tide and neap tide days
• Water temperature nearby, and the discharge of the Rhine at Lobith and the Meuse at Megen

WIDGETS
• Three home screen widgets, each with its own station
• For the widgets with a chart you also choose how many hours to look back and ahead
• The chart moves along by itself; tap it to open the app

FOR EVERYONE
• English and Dutch
• Works with TalkBack and larger text
• The latest data is kept, so the chart is there even without internet
• Manual and explanation of ebb, flood, spring tide and the agger in the app

PRIVACY
No account, no ads, no tracking. Your location is only used on your phone to pick the nearest station and is never sent anywhere.

FREE SOFTWARE
Waterstand is made by Marc Elvery, with help from Claude (Anthropic). The source code is open (GPL-3.0): github.com/doc-nl/waterstand

SOURCES
Water levels, forecasts and tides in the Netherlands: Rijkswaterstaat (rijkswaterstaatdata.nl). Germany: PEGELONLINE by the WSV (pegelonline.wsv.de) and BSH (bsh.de). Belgium: Hydrological Information Centre (waterinfo.vlaanderen.be). ALAT: Netherlands Hydrographic Service. Weather data by Open-Meteo.com (CC BY 4.0). Map: © OpenStreetMap contributors.
This is not an official app of Rijkswaterstaat or any other government body. Notifications can arrive late and forecasts can be off: for navigation and safety, always use the official notices and charts as well.
```

In het Engels zonder Belgische meetpunten: `• Stations in Germany too: switch them on in the settings`, en onder
SOURCES vervalt `Belgium: Hydrological Information Centre (waterinfo.vlaanderen.be).`

**Release notes (max. 500):** (430)

```
First version:
• Water level at the nearest station, with a chart of measurement, forecast and astronomical tide
• High and low water, including the double low water (agger)
• Tide calendar up to the end of 2027, with spring and neap tide
• Alarm at a threshold, also as a push notification
• Wind, water temperature, river discharge, sun and moon
• Height above LAT (ALAT) and water depth
• Widgets, night mode, English and Dutch
```

### Overig

Categorie *Weer* (of *Kaarten en navigatie*), tags getij/varen, e-mailadres voor contact (verplicht, wordt openbaar
getoond), website `https://doc-nl.github.io/waterstand/support.html`.

## 6. Afbeeldingen

- App-icoon 512 × 512 PNG in de projectmap `googleplay/`; de feature graphic (1024 × 500) staat per taal bij de
  schermafdrukken: `feature-graphic-nl.png` en `feature-graphic-en.png`. Er staan geen landen op.
- Schermafdrukken van versie 2026.12.1 (code 48, 24 december 2026), Nederlands en Engels, 1080 × 2160: in de projectmap
  `googleplay/screenshots-2026.12.1/`. Google Play neemt er hooguit acht per taal: 01 t/m 08, 09 en 10 zijn reserve. Opnieuw maken kan met
  `tools/screenshots/maak.sh`, zonder emulator.
- Telefoonscreenshots: minstens 2, PNG/JPEG, de lange zijde hooguit 2× de korte (dus moderne
  telefoonschermen van 20:9 eerst bijsnijden of een rand toevoegen; de set van 2026.12.1 is precies 2:1). Nodig voor gesloten test en
  productie; voor een interne test kan het later.

## 7. Later: uploaden vanuit een script

Na de eerste handmatige upload kan het ook automatisch via de Google Play Developer API met een
serviceaccount (Google Cloud), bijvoorbeeld vanuit GitHub Actions. Alleen als je dat wilt; het
vraagt een JSON-sleutel die geheim moet blijven.
