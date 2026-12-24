# App Store-vermelding Waterstand (iOS)

*[English](listing.en.md)*

Concept bij versie 2026.12.1, bijgewerkt op 24 december 2026. Tussen haakjes staat het aantal tekens. De Engelse
tekst staat in [listing.en.md](listing.en.md): zet in App Store Connect Nederlands als hoofdtaal en voeg
Engels toe als tweede taal.

## Naam (max. 30)

**Waterstand – getij in NL** (24)

"Waterstand" alleen is waarschijnlijk al bezet in de App Store. Alternatieven: *Waterstand NL*,
*Waterstand & getij*. Geen "Rijkswaterstaat" of "RWS" in naam of ondertitel: Apple weigert
namen die een band met een organisatie suggereren die er niet is (richtlijn 5.2).
De naam op het beginscherm blijft gewoon *Waterstand*.

## Ondertitel (max. 30)

**Meting, verwachting en getij** (28)

## Promotietekst (max. 170, kan altijd zonder nieuwe versie worden aangepast)

```
Hoog- of laagwater? Zie meteen de waterstand bij jou in de buurt: gemeten, verwacht en astronomisch, met getijkalender, wind en een melding bij hoogwater. Zonder reclame.
```

(170)

## Beschrijving (max. 4000)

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

WIDGETS EN SIRI
• Drie widgets voor je beginscherm, elk met een eigen meetpunt
• Bij de widgets met grafiek kies je ook hoeveel uur je terug en vooruit kijkt
• Vraag Siri naar de waterstand of het volgende hoog- of laagwater

VOOR IEDEREEN
• Nederlands en Engels
• Werkt met VoiceOver, Stembediening, grotere tekst en Verminder beweging
• De laatste gegevens blijven bewaard, dus de grafiek staat er ook zonder internet
• Handleiding en uitleg over eb, vloed, springtij en de agger in de app

PRIVACY
Geen account, geen reclame, geen tracking. Je locatie wordt alleen op je toestel gebruikt om het dichtstbijzijnde meetpunt te kiezen en wordt nergens naartoe gestuurd.

VRIJE SOFTWARE
Waterstand is gemaakt door Marc Elvery, met hulp van Claude (Anthropic). De broncode is open (GPL-3.0): github.com/doc-nl/waterstand

BRONNEN
Waterstanden, verwachtingen en getij in Nederland: Rijkswaterstaat (rijkswaterstaatdata.nl). Duitsland: PEGELONLINE van de WSV (pegelonline.wsv.de) en BSH (bsh.de). België: Hydrologisch Informatiecentrum (waterinfo.vlaanderen.be). ALAT: Dienst der Hydrografie. Weerdata door Open-Meteo.com (CC BY 4.0).
Dit is geen officiële app van Rijkswaterstaat of een andere overheid. Meldingen kunnen te laat komen en verwachtingen kunnen afwijken: gebruik voor navigatie en veiligheid altijd ook de officiële berichten en kaarten.
```

(3434)

Zonder Belgische meetpunten veranderen in de beschrijving alleen deze twee regels:

- `• Ook meetpunten in Duitsland en België, aan te zetten in de instellingen` wordt
  `• Ook meetpunten in Duitsland, aan te zetten in de instellingen`
- onder BRONNEN vervalt `België: Hydrologisch Informatiecentrum (waterinfo.vlaanderen.be).`

De Android-app wordt hier bewust niet genoemd: Apple staat namen van andere mobiele platforms in de
vermelding niet toe (richtlijn 2.3.10).

## Trefwoorden (max. 100 bytes, komma's zonder spaties)

```
getij,eb,vloed,hoogwater,laagwater,springtij,NAP,varen,zeilen,boot,vissen,wadlopen,tij,zee,rivier
```

(97 bytes) Woorden uit de naam en ondertitel (waterstand, meting, verwachting) hoeven er niet
in; Apple telt die al mee. "Rijkswaterstaat" laat ik eruit (naam van een ander, kan tot
afwijzing leiden); het staat wel in de beschrijving.

## Nieuw in deze versie

Bij de eerste versie vraagt Apple hier niet om; deze tekst is voor TestFlight en als basis voor de volgende versie.

```
Eerste versie:
• Waterstand van het dichtstbijzijnde meetpunt, met grafiek van meting, verwachting en astronomisch getij
• Hoog- en laagwater, ook bij een dubbel laagwater (agger)
• Getijkalender tot en met 2027, met springtij en doodtij
• Alarm bij een grens, ook als pushmelding
• Wind, watertemperatuur, rivierafvoer, zon en maan
• Hoogte t.o.v. ALAT en waterdiepte
• Widgets, Siri, nachtmodus, Nederlands en Engels
```

## Overige velden

| Veld | Voorstel |
|---|---|
| Primaire categorie | Weer |
| Secundaire categorie | Navigatie |
| Prijs | Gratis |
| Leeftijd | 4+ (geen gevoelige inhoud) |
| Copyright | 2026 Marc Elvery (Apple zet het ©-teken er zelf voor) |
| Ondersteunings-URL | https://doc-nl.github.io/waterstand/support.html (Engels: met `#en` erachter) |
| Privacybeleid-URL | https://doc-nl.github.io/waterstand/privacy.html (Engels: met `#en` erachter) |
| App-privacy ("voedingslabel") | Geen gegevens verzameld |
| Versleuteling | Alleen HTTPS, geen eigen versleuteling. Staat vast in `Waterstand-Info.plist` (`ITSAppUsesNonExemptEncryption` = NO), dus App Store Connect vraagt er bij het uploaden niet meer naar |
| Talen | Nederlands (hoofdtaal), Engels |

## Afbeeldingen

- **Header** (5244 × 2950): [`header.png`](header.png), gemaakt uit [`header.svg`](header.svg) met
  `ios/tools/maak_header_getij.py`. Er staat geen tekst op, dus hij past bij beide talen.
- **Schermafdrukken**: gemaakt met versie 2026.12.1 (build 42) op 24 december 2026, in het Nederlands en het Engels, met
  `ios/tools/screenshots.sh` en daarna `ios/tools/screenshots/afwerken.py`. Nodig zijn iPhone 6,9"
  (1320 × 2868, staand) en, omdat de app ook op iPad draait, iPad 13" (2064 × 2752). Kleinere formaten schaalt Apple zelf.
  Voor de iPad zijn 1, 2, 4, 5 en 6 het mooist: de andere schermen openen daar als klein venster of zijn deels leeg.

De volgorde, met Hoek van Holland op donderdag 26 november 2026, 9:41 uur (twee dagen na volle maan,
springtij, met een dubbel laagwater):

| # | Scherm | Bijschrift |
|---|---|---|
| 1 | Hoofdscherm, 12 uur terug en vooruit | De waterstand bij jou in de buurt |
| 2 | Cursor op hoogwater | Tik en zie elk tijdstip |
| 3 | Getijkalender | Hoog- en laagwater voor elke dag |
| 4 | Alarm met eigen grens | Een melding als het water te hoog komt |
| 5 | Widgets op het beginscherm | Altijd in beeld |
| 6 | ALAT met waterdiepte | De echte diepte op jouw locatie |
| 7 | Zon en maan | Springtij, maan en schemering |
| 8 | Meetpunt op de kaart | Ruim 300 meetpunten |
| 9 | Nachtmodus | Rood licht voor in het donker |
| 10 | Wind en water | Wind, watertemperatuur en rivierafvoer |

## Nog te doen voor het indienen

- Toestemming of token van het HIC voor de Belgische meetpunten: zonder token is geautomatiseerd gebruik beperkt.
- Toegankelijkheidslabels in App Store Connect pas invullen na een test met VoiceOver en Stembediening op een echte iPhone.
