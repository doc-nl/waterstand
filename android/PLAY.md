# Waterstand in Google Play

Concept, december 2026. Eerst alleen als **test** (zoals TestFlight bij iOS); openbaar pas later.

## 1. De app bundle (.aab)

Google Play wil een ondertekende app bundle (`.aab`) met `targetSdk` 36 (Android 16, verplicht
voor nieuwe apps sinds 31 augustus 2026). Versie 2.8 (code 19) voldoet daaraan.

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
   - Privacybeleid: URL van `PRIVACY.md` (zie hieronder)
   - App-toegang: alle functies zonder inloggen
   - Advertenties: nee
   - Inhoudsclassificatie: vragenlijst, categorie *Hulpprogramma's/overig*; alles nee → PEGI 3
   - Doelgroep: 18+ (of 13+); niet gericht op kinderen
   - Gegevensveiligheid: zie hieronder
   - Overheidsapp: nee. Financiële functies: geen. Gezondheid: geen. Nieuwsapp: nee.
3. *Testen → Interne test → Testers*: maak een lijst met e-mailadressen (Google-accounts).
4. *Interne test → Nieuwe release*: Play App Signing accepteren, `waterstand-2.8.aab` uploaden,
   releasenotities (zie onder), *Opslaan → Controleren → Uitrol starten*.
5. Deel de testlink (*Testers → Link kopiëren*) met de testers. Zij accepteren in de browser en
   installeren de app dan gewoon uit de Play Store.

## 4. Gegevensveiligheid (Data safety)

- Verzamelt of deelt de app gebruikersgegevens? **Nee.** De locatie blijft op het toestel
  (Google telt alleen gegevens die het toestel verlaten). Instellingen staan alleen lokaal.
- Gegevens versleuteld tijdens overdracht: ja (alle verbindingen via HTTPS).
- Verwijderen van gegevens: niet van toepassing (geen account).

## 5. Store-vermelding

**Naam (max. 30):** Waterstand – getij in NL

**Korte beschrijving (max. 80):** Waterstand, verwachting en getij van het meetpunt bij jou in de buurt. (72)

**Volledige beschrijving (max. 4000):**

```
Waterstand laat de actuele waterstand zien van het dichtstbijzijnde meetpunt, met een duidelijke grafiek van de meting, de verwachting en het astronomisch getij. Handig voor zeilers, sloepvaarders, vissers, kanoërs, wadlopers en iedereen die bij het water woont of werkt.

IN ÉÉN OOGOPSLAG
• Groot getal met de waterstand in cm NAP en de trend (cm per uur)
• Eerstvolgend hoog- en laagwater, met tijden en hoogtes, ook bij dubbel laagwater (agger)
• Opzet of verlaging: hoeveel de verwachting afwijkt van het astronomisch getij

DE GRAFIEK
• Meting (blauw), verwachting (oranje) en astronomisch getij in één grafiek
• Tot 48 uur terug en 48 uur vooruit; zoom met twee vingers uit tot vier dagen
• Sleep met één vinger een cursor over de grafiek: het grote getal en de legenda volgen mee
• Dubbeltik brengt je terug naar nu

MEETPUNTEN
• Kiest automatisch het dichtstbijzijnde meetpunt, of kies zelf in een lijst of op de kaart
• Ruim 300 meetpunten van Rijkswaterstaat: kust, Waddenzee, Zeeland en de grote rivieren
• Ook meetpunten in Duitsland en België
• Veeg over de naam naar het volgende meetpunt in de buurt

ALARM
• Grenzen van Rijkswaterstaat of een eigen niveau
• Boven of onder de grens kleurt de grafiek mee

ZON EN MAAN
• Zon- en maanopkomst en -ondergang, schemering
• Maanfase en springtij of doodtij

EXTRA
• Nachtmodus met rood licht, zodat je ogen aan het donker gewend blijven
• Scherm aan laten, bijvoorbeeld aan boord

PRIVACY
Geen account, geen reclame, geen tracking. Je locatie wordt alleen op je toestel gebruikt om het dichtstbijzijnde meetpunt te kiezen en wordt nergens naartoe gestuurd.

VRIJE SOFTWARE
Waterstand is gemaakt door Marc Elvery, met hulp van Claude (Anthropic). De broncode is open (GPL-3.0) en staat op GitHub, samen met een versie voor iPhone en voor ESP32-schermen: github.com/doc-nl/waterstand-esp32

BRONNEN
Rijkswaterstaat (open data), Pegelonline (WSV) en BSH (Duitsland), Hydrologisch Informatiecentrum (België), kaart © OpenStreetMap-bijdragers.
Dit is geen officiële app van Rijkswaterstaat. Gebruik voor navigatie altijd ook de officiële berichten en kaarten.
```

**Releasenotities 2.8 (max. 500):**

```
<nl-NL>
Eerste testversie in Google Play. Nieuw sinds 2.0:
• Belgische en Duitse meetpunten, met kaart en landenkeuze
• Locatiepijltje op de kaart: terug naar het meetpunt het dichtst bij je
• 16 extra RWS-meetpunten, o.a. Noordzee-platforms (cm MSL)
• Grafiek tot 48 uur terug en vooruit, uitzoomen tot 4 dagen
• Maanscherm met sluitknop; maanfase duidelijker op hoofdscherm
• Klikbare bronvermelding Rijkswaterstaat
• Geschikt voor Android 16, inclusief het nieuwe terug-gebaar
</nl-NL>
```

**Overig:** categorie *Weer* (of *Kaarten en navigatie*), tags getij/varen, e-mailadres voor
contact (verplicht, wordt openbaar getoond), website `https://github.com/doc-nl/waterstand-esp32`.

## 6. Afbeeldingen

- App-icoon 512 × 512 PNG en feature graphic 1024 × 500: in de projectmap `googleplay/`.
- Telefoonscreenshots: minstens 2, PNG/JPEG, de lange zijde hooguit 2× de korte (dus moderne
  telefoonschermen van 20:9 eerst bijsnijden of een rand toevoegen). Nodig voor gesloten test en
  productie; voor een interne test kan het later.

## 7. Later: uploaden vanuit een script

Na de eerste handmatige upload kan het ook automatisch via de Google Play Developer API met een
serviceaccount (Google Cloud), bijvoorbeeld vanuit GitHub Actions. Alleen als je dat wilt; het
vraagt een JSON-sleutel die geheim moet blijven.
