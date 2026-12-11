#!/usr/bin/env python3
"""Genereer include/stations.h uit de bewaarde meetpuntenlijsten.

    python3 tools/genereer_stations.py

Invoer (in tools/):
  stations_2026-12-04.json      alle meetpunten waar Rijkswaterstaat op 4 december 2026
                                een waterhoogte t.o.v. NAP mat (meting in de laatste 6 uur),
                                met per meetpunt of de verwachting (v) en het astronomisch
                                getij (a) toen ook geleverd werden.
                                Velden: [code, naam, lat, lon, "va"]
  stations_extra_2026-12-10.json
                                16 meetpunten die op 10 december 2026 bij een nieuwe scan van
                                de catalogus nog ontbraken: Noordzee-platforms die t.o.v.
                                gemiddeld zeeniveau meten (MSL, vlag "m", op zee "k"), Epen Geul
                                Cottessen (rond +11980 cm NAP) en enkele andere.
                                Velden: [code, naam, lat, lon, "vakm"]
  stations_alle_drie_2026-12-02.json
                                de 61 meetpunten die volgens de catalogus meting, verwachting
                                en astronomisch getij hebben. Die blijven er altijd in, ook als
                                een reeks even niet geleverd wordt, en gelden als getijstation.

De lijst is gemaakt door de catalogus (METADATASERVICES/OphalenCatalogus) op te halen,
alle locaties met WATHTE/NAP/OW-meting te nemen en per locatie de laatste 6 uur meting en
de komende 24 uur verwachting en astronomisch getij op te vragen. De catalogus is enkele
megabytes groot, te veel voor de ESP32; daarom zit de lijst in de firmware.

Alleen de standaardbibliotheek van Python is nodig.
"""
import json
import unicodedata
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
UITVOER = TOOLS.parent / "include" / "stations.h"


def ascii(tekst):
    # Het lettertype op het scherm kent alleen ASCII.
    return unicodedata.normalize("NFKD", tekst).encode("ascii", "ignore").decode()


def main():
    actief = json.loads((TOOLS / "stations_2026-12-04.json").read_text())
    drie = json.loads((TOOLS / "stations_alle_drie_2026-12-02.json").read_text())

    getij = {s[0] for s in drie}
    rijen = {s[0]: list(s) for s in actief}
    for s in json.loads((TOOLS / "stations_extra_2026-12-10.json").read_text()):
        rijen[s[0]] = list(s)
    for code, naam, lat, lon in drie:
        if code not in rijen:
            rijen[code] = [code, naam, lat, lon, "va"]

    regels = [
        "// Automatisch gegenereerd door tools/genereer_stations.py. Niet met de hand aanpassen.",
        f"// Meetpunten met een gemeten waterhoogte t.o.v. NAP of MSL ({len(rijen)} stuks), met welke",
        "// andere reeksen ze leveren.",
        "#pragma once",
        "",
        "#include <stdint.h>",
        "",
        "enum StationFlags : uint8_t {",
        "  ST_VERWACHTING = 1,   // levert een verwachting",
        "  ST_ASTRONOMISCH = 2,  // levert een astronomisch getij",
        "  ST_GETIJ = 4,         // getijstation: ontbrekend astronomisch getij mag van een buur komen",
        "  ST_ZEE = 8,           // op zee: ook zonder verwachting of astronomisch getij volwaardig",
        "  ST_MSL = 16,          // hoogte t.o.v. gemiddeld zeeniveau (MSL) in plaats van NAP",
        "};",
        "",
        "struct Station {",
        "  const char *code;",
        "  const char *naam;",
        "  float lat;",
        "  float lon;",
        "  uint8_t flags;",
        "  // Meer dan alleen een meting: geschikt als automatisch gekozen meetpunt.",
        "  bool full() const { return flags & (ST_VERWACHTING | ST_ASTRONOMISCH | ST_ZEE); }",
        "};",
        "",
        "static const Station STATIONS[] = {",
    ]
    for code in sorted(rijen):
        _, naam, lat, lon, f = rijen[code]
        vlag = []
        if "v" in f:
            vlag.append("ST_VERWACHTING")
        if "a" in f:
            vlag.append("ST_ASTRONOMISCH")
        if (code in getij or "a" in f) and "m" not in f:  # zoals de apps: zeeplatforms (MSL) lenen niet
            vlag.append("ST_GETIJ")
        if "k" in f:
            vlag.append("ST_ZEE")
        if "m" in f:
            vlag.append("ST_MSL")
        flags = " | ".join(vlag) if vlag else "0"
        naam = ascii(naam).replace('"', "'")
        regels.append(f'  {{"{code}", "{naam}", {lat:.6f}f, {lon:.6f}f, {flags}}},')
    regels += [
        "};",
        "",
        "static const int AANTAL_STATIONS = sizeof(STATIONS) / sizeof(STATIONS[0]);",
        "",
    ]
    UITVOER.write_text("\n".join(regels))
    print(f"{len(rijen)} meetpunten geschreven naar {UITVOER}")


if __name__ == "__main__":
    main()
