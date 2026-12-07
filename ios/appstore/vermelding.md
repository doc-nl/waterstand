# App Store-vermelding Waterstand (iOS)

Concept, december 2026. Tekens tellen zoals App Store Connect ze telt (limieten tussen haakjes).

## Naam (max. 30)

**Waterstand – getij in NL** (24)

"Waterstand" alleen is waarschijnlijk al bezet in de App Store. Alternatieven: *Waterstand NL*,
*Waterstand & getij*. Geen "Rijkswaterstaat" of "RWS" in naam of ondertitel: Apple weigert
namen die een band met een organisatie suggereren die er niet is (richtlijn 5.2).
De naam op het beginscherm blijft gewoon *Waterstand*.

## Ondertitel (max. 30)

**Meting, verwachting en getij** (28)

## Promotietekst (max. 170, kan altijd zonder nieuwe versie worden aangepast)

Hoog- of laagwater? Zie meteen de waterstand bij jou in de buurt: gemeten, verwacht en
astronomisch, met springtij, maan en watertemperatuur. Gratis en zonder reclame.

(167)

## Beschrijving (max. 4000)

Waterstand laat de actuele waterstand zien van het dichtstbijzijnde meetpunt van
Rijkswaterstaat, met een duidelijke grafiek van de meting, de verwachting en het astronomisch
getij. Handig voor zeilers, sloepvaarders, vissers, kanoërs, wadlopers en iedereen die bij het
water woont of werkt.

IN ÉÉN OOGOPSLAG
• Groot getal met de waterstand in cm NAP en de trend (cm per uur)
• Eerstvolgend hoog- en laagwater, met tijden en hoogtes, ook bij dubbel laagwater (agger)
• Opzet of verlaging: hoeveel de verwachting afwijkt van het astronomisch getij

DE GRAFIEK
• Meting (blauw), verwachting (oranje) en astronomisch getij in één grafiek
• Tot 24 uur terug en 24 uur vooruit; knijp om te zoomen van 1 tot 48 uur
• Sleep met één vinger een cursor over de grafiek: het grote getal en de legenda volgen mee
• Dubbeltik brengt je terug naar nu

MEETPUNTEN
• Kiest automatisch het dichtstbijzijnde meetpunt, of kies zelf uit 155 meetpunten met
  verwachting of getij (307 als je ook meetpunten met alleen een meting toont)
• Langs de kust, op de Waddenzee, in Zeeland en op de grote rivieren
• Veeg over de naam naar het volgende meetpunt in de buurt

ALARM
• Grenzen van Rijkswaterstaat of een eigen niveau
• Boven of onder de grens kleurt de grafiek mee, zodat je direct ziet wanneer het water te hoog
  of te laag staat

ZON, MAAN EN GETIJ
• Zon- en maanopkomst en -ondergang, burgerlijke en nautische schemering
• Maanfase en de eerstvolgende springtij- en doodtijdag voor jouw meetpunt
• Getijverschil van vandaag vergeleken met het gemiddelde, voor vier weken

EXTRA
• Watertemperatuur van het dichtstbijzijnde meetpunt
• Afvoer van de Rijn bij Lobith en de Maas bij Megen, met verwachting
• Nachtmodus met rood licht, zodat je ogen aan het donker gewend blijven
• Scherm aan laten, bijvoorbeeld aan boord
• Vaarplanner voor Dordrecht – Moerdijk: beste vertrektijd met stroming, getij en wind

PRIVACY
Geen account, geen reclame, geen tracking. Je locatie wordt alleen op je toestel gebruikt om het
dichtstbijzijnde meetpunt te kiezen en wordt nergens naartoe gestuurd.

VRIJE SOFTWARE
Waterstand is gemaakt door Marc Elvery, met hulp van Claude (Anthropic). De broncode is open
(GPL-3.0) en staat op GitHub, samen met een versie voor Android en voor ronde en brede
ESP32-schermen: github.com/doc-nl/waterstand-esp32

BRONNEN
Waterstanden, verwachtingen, astronomisch getij, watertemperatuur en afvoer: Rijkswaterstaat
(open data, waterinfo). Wind in de vaarplanner: Open-Meteo.com (CC BY 4.0).
Dit is geen officiële app van Rijkswaterstaat. Gebruik voor navigatie altijd ook de officiële
berichten en kaarten.

## Trefwoorden (max. 100 bytes, komma's zonder spaties)

```
getij,eb,vloed,hoogwater,laagwater,springtij,NAP,varen,zeilen,boot,vissen,wadlopen,tij,zee,rivier
```

(97 bytes) Woorden uit de naam en ondertitel (waterstand, meting, verwachting) hoeven er niet
in; Apple telt die al mee. "Rijkswaterstaat" laat ik eruit (merknaam van een ander, kan tot
afwijzing leiden); het staat wel in de beschrijving.

## Nieuw in deze versie

Eerste versie in de App Store. Waterstand van het dichtstbijzijnde meetpunt van Rijkswaterstaat
met meting, verwachting en astronomisch getij, alarmgrenzen, zon en maan, watertemperatuur en
afvoer.

## Overige velden

| Veld | Voorstel |
|---|---|
| Primaire categorie | Weer |
| Secundaire categorie | Navigatie |
| Prijs | Gratis |
| Leeftijd | 4+ (geen gevoelige inhoud) |
| Copyright | © 2026 Marc Elvery |
| Ondersteunings-URL | https://github.com/doc-nl/waterstand-esp32 |
| Privacybeleid-URL | Nodig; bijvoorbeeld een PRIVACY.md in de repo (tekst hierboven onder Privacy) |
| App-privacy ("voedingslabel") | Geen gegevens verzameld |
| Taal | Nederlands |

## Screenshots

Gemaakt met `ios/tools/screenshots.sh` in de simulator, met de demostand van de app: meetpunt
Hoek van Holland, statusbalk 9:41, **donderdag 26 november 2026**. Alle waarden zijn echte
gegevens van Rijkswaterstaat van die ochtend (meting tot 9:41, de verwachting zoals die toen gold,
astronomisch getij).

Waarom die dag: twee dagen na volle maan (24 november), springtij met het grootste
getijverschil van die maand bij Hoek van Holland (ruim 2 m astronomisch). Hoogwater om 03:20 en
15:40, en rond 9:41 het dubbele laagwater (agger) dat typisch is voor Hoek van Holland. De meting
lag die dag 20 tot 30 cm onder het astronomisch getij, dus de drie lijnen liggen goed zichtbaar
uit elkaar.

De bestanden staan in `screenshots/`. Op de iPad is de datum naast 09:41 (simctl zette er "Sun 26 Nov" neer) en het venstergreepje rechtsonder achteraf weggehaald.

Vereiste formaten (App Store Connect, 2026): iPhone 6,9" 1320 × 2868 (staand) en, omdat de app
ook op iPad draait, iPad 13" 2064 × 2752. Kleinere formaten schaalt Apple zelf.

| # | Scherm | Bijschrift (als er een kader met tekst om komt) |
|---|---|---|
| 1 | Hoofdscherm, ±12 uur | De waterstand bij jou in de buurt |
| 2 | Cursor op hoogwater 15:40 | Schuif door de tijd |
| 3 | Alarm eigen niveau 100 cm | Zie direct wanneer het water te hoog staat |
| 4 | 24 uur terug en vooruit | Twee dagen getij in één grafiek |
| 5 | Zon en maan | Springtij, maan en schemering |
| 6 | Watertemperatuur en afvoer | Watertemperatuur en rivierafvoer |
| 7 | Meetpunt kiezen | 155 meetpunten van Rijkswaterstaat |
| 8 | Nachtmodus | Nachtmodus met rood licht |
| 9 | Instellingen | Gratis, open en zonder reclame |
