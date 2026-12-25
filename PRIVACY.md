# Privacyverklaring Waterstand

Geldt voor de apps *Waterstand* voor Android en iOS en de firmware voor de ESP32-schermen.
Laatst bijgewerkt: 25 december 2026.
Webversie: https://doc-nl.github.io/waterstand/privacy.html

## Kort gezegd

Waterstand verzamelt geen persoonsgegevens. Er is geen account, geen reclame, geen tracking en
geen analyse van het gebruik. De maker krijgt niets van jou te zien.

## Locatie

De ESP32-schermen gebruiken alleen de plaats die je zelf op het scherm kiest (of in `secrets.h` zet). Die plaats en je wifigegevens blijven op het scherm; het wifiwachtwoord staat daar onversleuteld in het geheugen. Ze halen gegevens bij Rijkswaterstaat op, de wind bij Open-Meteo (met de coördinaten van het meetpunt, niet van je plaats; uit te zetten in de instellingen) en de juiste tijd bij een tijdserver.

Laat je het scherm je locatie bepalen via wifi in de buurt, dan stuurt het één keer de adressen (MAC) en de sterkte van de wifinetwerken om je heen, zonder namen, naar [beaconDB](https://beacondb.net/). Dat gebeurt alleen als je daar zelf op tikt. beaconDB ziet daarbij ook je internetadres. Volgens het [privacybeleid](https://beacondb.net/privacy) bewaart de dienst de meegestuurde netwerken niet en worden de serverlogs na 28 dagen gewist.

Als je toestemming geeft, gebruikt de app je locatie om het dichtstbijzijnde meetpunt te kiezen.
Dat gebeurt alleen op je toestel. Je locatie wordt nergens naartoe gestuurd. Kiest de app het dichtstbijzijnde meetpunt, dan kan de dienst waar hij de gegevens ophaalt daaruit wel ongeveer afleiden in welke omgeving je bent. De app onthoudt alleen de
laatst bekende locatie, op je toestel, zodat hij meteen het goede meetpunt toont. Die locatie gaat niet mee in
de reservekopie van je toestel.
Zonder toestemming werkt de app ook; je kiest dan zelf een meetpunt.

## Wat de app wel ophaalt

De app haalt openbare gegevens op bij deze diensten. Daarbij stuurt hij alleen mee welk meetpunt
en welke periode hij nodig heeft, nooit je locatie:

- Rijkswaterstaat (waterstanden, verwachtingen, astronomisch getij, watertemperatuur, afvoer)
- Pegelonline (WSV) en BSH (Duitsland), Hydrologisch Informatiecentrum (België)
- Kaart: OpenStreetMap op Android, Apple Kaarten op iOS (kaarttegels van het gebied dat je bekijkt, alleen als je de kaart opent)
- Open-Meteo (wind bij het gekozen meetpunt, met de coördinaten van dat meetpunt; uit te zetten in de instellingen)

Zoals bij elke internetverbinding zien die diensten het IP-adres van je toestel. Wat zij daarmee
doen staat in hun eigen privacyverklaring.

## Op je toestel

Je instellingen (gekozen meetpunt, alarmgrens, weergave) en een tijdelijke kopie van de
opgehaalde gegevens worden op je toestel bewaard en gaan niet naar de maker. Verwijder je de app, dan zijn
ze weg. Maakt je toestel een reservekopie (iCloud of Google), dan gaan je instellingen daarin mee.

## Kinderen

De app is geschikt voor iedereen en verzamelt van niemand gegevens, ook niet van kinderen.

## Contact

Vragen? Kijk op https://doc-nl.github.io/waterstand/support.html of maak een issue aan op https://github.com/doc-nl/waterstand/issues.
Maker: Marc Elvery.

---

# Privacy policy (English)

Applies to the *Waterstand* apps for Android and iOS and the firmware for the ESP32 displays.
Last updated: 25 December 2026.
Web version: https://doc-nl.github.io/waterstand/privacy.html#en

## In short

Waterstand does not collect any personal data. There is no account, no advertising, no tracking
and no usage analytics. The maker never sees anything about you.

## Location

The ESP32 displays only use the town you choose on the display (or set in `secrets.h`). That town and your Wi-Fi details stay on the display; the Wi-Fi password is stored there unencrypted. They fetch data from Rijkswaterstaat, the wind from Open-Meteo (with the station's coordinates, not those of your town; can be switched off in the settings) and the correct time from a time server.

If you let the display find your location from nearby Wi-Fi, it sends the addresses (MAC) and signal strengths of the Wi-Fi networks around you, without their names, to [beaconDB](https://beacondb.net/) once. This only happens when you tap that button yourself. beaconDB also sees your internet address. According to its [privacy policy](https://beacondb.net/privacy), the service does not keep the networks sent and deletes its server logs after 28 days.

If you give permission, the app uses your location to pick the nearest station.
This happens on your device only. Your location is never sent anywhere. If the app picks the nearest station, the service it fetches the data from can roughly tell from that which area you are in. The app only remembers the last
known location, on your device, so it can show the right station straight away. That location is not included in
your device's backup.
The app also works without permission; you then choose a station yourself.

## What the app does fetch

The app fetches public data from these services. It only sends which station and which time
period it needs, never your location:

- Rijkswaterstaat (water levels, forecasts, astronomical tide, water temperature, discharge)
- Pegelonline (WSV) and BSH (Germany), Hydrological Information Centre (Belgium)
- Map: OpenStreetMap on Android, Apple Maps on iOS (map tiles of the area you are looking at, only when you open the map)
- Open-Meteo (wind at the chosen station, with that station's coordinates; can be switched off in the settings)

As with any internet connection, these services see your device's IP address. What they do with
it is described in their own privacy policies.

## On your device

Your settings (chosen station, alarm threshold, display, language) and a temporary copy of the
fetched data are stored on your device and are not sent to the developer. If you delete the app, they are
gone. If your device makes a backup (iCloud or Google), your settings are included in it.

## Children

The app is suitable for everyone and collects no data from anyone, including children.

## Contact

Questions? See https://doc-nl.github.io/waterstand/support.html#en or open an issue at https://github.com/doc-nl/waterstand/issues.
Maker: Marc Elvery.
