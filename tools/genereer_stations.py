#!/usr/bin/env python3
"""Genereer include/stations.h met alle Rijkswaterstaat-meetpunten die een
gemeten waterstand, een verwachting en een astronomisch getij (t.o.v. NAP)
hebben.

Gebruik:
    python3 tools/genereer_stations.py            # haalt de catalogus online op
    python3 tools/genereer_stations.py lijst.json # gebruikt een eerder bewaarde lijst

De catalogus van Rijkswaterstaat is enkele megabytes groot en te zwaar om op
de ESP32 te verwerken. Daarom maken we de lijst vooraf en bouwen we hem in de
firmware in. Draai dit script opnieuw als er meetpunten bijkomen of verdwijnen.

Alleen de standaardbibliotheek van Python is nodig.
"""
import json
import sys
import unicodedata
import urllib.request
from pathlib import Path

CATALOGUS_URL = (
    "https://ddapi20-waterwebservices.rijkswaterstaat.nl"
    "/METADATASERVICES/OphalenCatalogus"
)
UITVOER = Path(__file__).resolve().parent.parent / "include" / "stations.h"


def haal_catalogus():
    body = json.dumps({
        "CatalogusFilter": {
            "Grootheden": True, "Eenheden": True, "Compartimenten": True,
            "Hoedanigheden": True, "ProcesTypes": True,
        }
    }).encode()
    req = urllib.request.Request(
        CATALOGUS_URL, data=body, headers={"Content-Type": "application/json"}
    )
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.load(r)


def stations_uit_catalogus(cat):
    # Zoek de metadata-id's voor WATHTE t.o.v. NAP per procestype.
    gezocht = {}
    for m in cat["AquoMetadataLijst"]:
        if (m.get("Grootheid", {}).get("Code") == "WATHTE"
                and m.get("Hoedanigheid", {}).get("Code") == "NAP"
                and m.get("Compartiment", {}).get("Code") == "OW"
                and m.get("ProcesType") in ("meting", "verwachting", "astronomisch")):
            gezocht[m["AquoMetadata_MessageID"]] = m["ProcesType"]

    per_locatie = {}
    for k in cat["AquoMetadataLocatieLijst"]:
        pt = gezocht.get(k["AquoMetaData_MessageID"])
        if pt:
            per_locatie.setdefault(k["Locatie_MessageID"], set()).add(pt)

    stations = []
    for loc in cat["LocatieLijst"]:
        if len(per_locatie.get(loc["Locatie_MessageID"], ())) == 3:
            stations.append([loc["Code"], loc["Naam"], loc["Lat"], loc["Lon"]])
    return stations


def ascii(tekst):
    # Het lettertype op het scherm kent alleen ASCII.
    return unicodedata.normalize("NFKD", tekst).encode("ascii", "ignore").decode()


def schrijf_header(stations):
    stations = sorted(stations, key=lambda s: s[0])
    regels = [
        "// Automatisch gegenereerd door tools/genereer_stations.py. Niet met de hand aanpassen.",
        "// Meetpunten met meting, verwachting en astronomisch getij (WATHTE t.o.v. NAP).",
        "#pragma once",
        "",
        "struct Station {",
        "  const char *code;",
        "  const char *naam;",
        "  float lat;",
        "  float lon;",
        "};",
        "",
        "static const Station STATIONS[] = {",
    ]
    for code, naam, lat, lon in stations:
        naam = ascii(naam).replace('"', "'")
        regels.append(f'  {{"{code}", "{naam}", {lat:.6f}f, {lon:.6f}f}},')
    regels += [
        "};",
        "",
        "static const int AANTAL_STATIONS = sizeof(STATIONS) / sizeof(STATIONS[0]);",
        "",
    ]
    UITVOER.write_text("\n".join(regels))
    print(f"{len(stations)} meetpunten geschreven naar {UITVOER}")


def main():
    if len(sys.argv) > 1:
        stations = json.loads(Path(sys.argv[1]).read_text())
    else:
        stations = stations_uit_catalogus(haal_catalogus())
    if not stations:
        sys.exit("Geen meetpunten gevonden; is de API veranderd?")
    schrijf_header(stations)


if __name__ == "__main__":
    main()
