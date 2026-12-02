#!/usr/bin/env python3
"""Genereer include/grenzen.h met de grenswaarden die Rijkswaterstaat op Waterinfo
gebruikt (licht verhoogd, verhoogd, hoogwater/stormvloed, extreem hoogwater).

Gebruik:
    python3 tools/genereer_grenzen.py            # haalt de grenzen online op
    python3 tools/genereer_grenzen.py lijst.txt  # gebruikt een eerder bewaarde lijst

De grenzen staan niet in de Waterwebservices, alleen op waterinfo.rws.nl. Ze
veranderen zelden, dus we bouwen ze in de firmware in. Alleen de
standaardbibliotheek van Python is nodig.
"""
import json
import re
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
UITVOER = ROOT / "include" / "grenzen.h"
URL = ("https://waterinfo.rws.nl/api/chart/get?mapType=waterhoogte"
       "&locationCodes={code}&values=-1,1")


def klasse(label):
    l = label.lower()
    if "extreem" in l:
        return 3
    if "storm" in l or l.startswith("hoogwater"):
        return 2
    if "licht" in l:
        return 0
    if "verhoog" in l:
        return 1
    return None


def haal_online(codes):
    grenzen = {}
    for code in codes:
        req = urllib.request.Request(URL.format(code=code), headers={"Accept": "application/json"})
        with urllib.request.urlopen(req, timeout=30) as r:
            limits = json.load(r).get("limits") or []
        waarden = [0, 0, 0, 0]
        for lim in limits:
            k = klasse(lim.get("label", ""))
            if k is not None and lim.get("from") is not None:
                waarden[k] = int(lim["from"])
        if any(waarden):
            grenzen[code] = waarden
    return grenzen


def lees_lijst(pad):
    grenzen = {}
    for regel in Path(pad).read_text().splitlines():
        if not regel.strip() or regel.startswith("#"):
            continue
        code, *w = regel.split()
        grenzen[code] = [int(x) for x in w]
    return grenzen


def main():
    if len(sys.argv) > 1:
        grenzen = lees_lijst(sys.argv[1])
    else:
        codes = re.findall(r'\{"([^"]+)"', (ROOT / "include" / "stations.h").read_text())
        grenzen = haal_online(codes)
    regels = [
        "// Automatisch gegenereerd door tools/genereer_grenzen.py. Niet met de hand aanpassen.",
        "// Grenswaarden van Rijkswaterstaat (Waterinfo) in cm NAP; 0 = geen grens.",
        "#pragma once",
        "",
        "#include <stdint.h>",
        "",
        "struct Grenzen {",
        "  const char *code;",
        "  int16_t lichtVerhoogd, verhoogd, hoogwater, extreem;",
        "};",
        "",
        "static const Grenzen GRENZEN[] = {",
    ]
    for code in sorted(grenzen):
        w = grenzen[code]
        regels.append(f'  {{"{code}", {w[0]}, {w[1]}, {w[2]}, {w[3]}}},')
    regels += ["};", "", "static const int AANTAL_GRENZEN = sizeof(GRENZEN) / sizeof(GRENZEN[0]);", ""]
    UITVOER.write_text("\n".join(regels))
    print(f"{len(grenzen)} meetpunten met grenzen naar {UITVOER}")


if __name__ == "__main__":
    main()
