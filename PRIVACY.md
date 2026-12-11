# Privacyverklaring Waterstand

Geldt voor de apps *Waterstand* voor Android en iOS en de firmware voor de ESP32-schermen.
Laatst bijgewerkt: 11 december 2026.

## Kort gezegd

Waterstand verzamelt geen persoonsgegevens. Er is geen account, geen reclame, geen tracking en
geen analyse van het gebruik. De maker krijgt niets van jou te zien.

## Locatie

De ESP32-schermen gebruiken alleen de vaste plek die je zelf in `secrets.h` zet, en halen alleen gegevens bij Rijkswaterstaat op.

Als je toestemming geeft, gebruikt de app je locatie om het dichtstbijzijnde meetpunt te kiezen.
Dat gebeurt alleen op je toestel. Je locatie wordt nergens naartoe gestuurd en niet bewaard.
Zonder toestemming werkt de app ook; je kiest dan zelf een meetpunt.

## Wat de app wel ophaalt

De app haalt openbare gegevens op bij deze diensten. Daarbij stuurt hij alleen mee welk meetpunt
en welke periode hij nodig heeft, nooit je locatie:

- Rijkswaterstaat (waterstanden, verwachtingen, astronomisch getij, watertemperatuur, afvoer)
- Pegelonline (WSV) en BSH (Duitsland), Hydrologisch Informatiecentrum (België)
- Kaart: OpenStreetMap op Android, Apple Kaarten op iOS (kaarttegels van het gebied dat je bekijkt, alleen als je de kaart opent)
- RWSOS van Rijkswaterstaat en Open-Meteo (stroming en wind, alleen bij de stromingplanner)

Zoals bij elke internetverbinding zien die diensten het IP-adres van je toestel. Wat zij daarmee
doen staat in hun eigen privacyverklaring.

## Op je toestel

Je instellingen (gekozen meetpunt, alarmgrens, weergave) en een tijdelijke kopie van de
opgehaalde gegevens worden alleen op je toestel bewaard. Verwijder je de app, dan zijn ze weg.

## Kinderen

De app is geschikt voor iedereen en verzamelt van niemand gegevens, ook niet van kinderen.

## Contact

Vragen? Maak een issue aan op https://github.com/doc-nl/waterstand-esp32/issues.
Maker: Marc Elvery.

---

# Privacy policy (English)

Waterstand does not collect any personal data. There is no account, no ads, no tracking and no
analytics. With your permission, your location is used on your device only, to pick the nearest
gauging station; it is never sent anywhere or stored. The app downloads public water level data
from Rijkswaterstaat, Pegelonline/BSH, the Flemish Hydrological Information Centre, OpenStreetMap
map tiles (OpenStreetMap on Android, Apple Maps on iOS) and, for the current planner, Open-Meteo, sending only the station and time period it needs. Settings
and cached data stay on your device. Contact: https://github.com/doc-nl/waterstand-esp32/issues.
