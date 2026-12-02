# Waterstand ESP32

*[English below](#english)*

Firmware voor een rond ESP32-S3 touchscherm dat de actuele waterstand toont van het dichtstbijzijnde meetpunt van Rijkswaterstaat, met een grafiek van het verleden en de verwachting.

## Wat het doet

- Zoekt het dichtstbijzijnde Rijkswaterstaat-meetpunt bij een ingestelde locatie.
- Toont de actuele waterstand (cm t.o.v. NAP) groot in het midden van het ronde scherm.
- Tekent een grafiek met drie lijnen:
  - **Meting**: gemeten waterstand
  - **Verwachting**: voorspelde waterstand
  - **Astronomisch**: astronomisch getij
- Het venster is instelbaar: **1 tot 12 uur terug** en **1 tot 12 uur vooruit**, te bedienen via touch.

## Hardware

| Onderdeel | Details |
|---|---|
| Board | [Waveshare ESP32-S3-Touch-LCD-2.8C](https://www.waveshare.com/wiki/ESP32-S3-Touch-LCD-2.8C) |
| Scherm | rond, 2,8 inch, 480×480, capacitieve touch |
| Verbinding | wifi |

## Databron

Gegevens komen uit de openbare [WaterWebservices van Rijkswaterstaat](https://rijkswaterstaatdata.nl/waterdata/). Dit project is niet verbonden aan Rijkswaterstaat.

## Status

In ontwikkeling. Bouwen en flashen wordt beschreven zodra de eerste versie werkt.

## Structuur

```
src/        broncode van de firmware
include/    headers en configuratie
docs/       documentatie en afbeeldingen
```

## Licentie

[GPL-3.0](LICENSE): je mag het vrij gebruiken en aanpassen, zolang afgeleide versies ook onder GPL-3.0 open source blijven.

---

## English

Firmware for a round ESP32-S3 touch display that shows the current water level of the nearest Rijkswaterstaat (Dutch water authority) gauge, with a graph of measured, forecast and astronomical tide. The window is adjustable from 1 to 12 hours back and 1 to 12 hours ahead.

Hardware: Waveshare ESP32-S3-Touch-LCD-2.8C (round, 480×480, touch). Data: Rijkswaterstaat WaterWebservices (public). Not affiliated with Rijkswaterstaat. License: GPL-3.0.
