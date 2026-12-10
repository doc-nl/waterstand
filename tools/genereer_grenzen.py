#!/usr/bin/env python3
"""Genereer include/grenzen.h met de grenswaarden die Rijkswaterstaat op Waterinfo
gebruikt: verlaagd (ondergrens), licht verhoogd, verhoogd, hoogwater/stormvloed en
extreem hoogwater.

Gebruik:
    python3 tools/genereer_grenzen.py                    # haalt de grenzen online op
    python3 tools/genereer_grenzen.py tools/grenzen.txt  # gebruikt een bewaarde lijst

De grenzen staan niet in de Waterwebservices, alleen op waterinfo.rws.nl. Ze
veranderen zelden, dus we bouwen ze in de firmware in. Alleen de
standaardbibliotheek van Python is nodig. tools/grenzen.txt is de laatst
opgehaalde lijst (regel: code en vijf waarden in cm NAP, X = geen grens).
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
GEEN = None


def klasse(label):
    """0 = verlaagd (ondergrens), 1-4 = licht verhoogd t/m extreem, None = overslaan."""
    l = label.lower().strip()
    if l.startswith(("normaal", "normale", "streefpeil", "strefpeil")):
        return None
    if l.startswith(("verla", "verlagd", "laagwater")):
        return 0
    if "extreem" in l:
        return 4
    if "storm" in l or l.startswith(("hoogwater", "hoog water")):
        return 3
    if "licht" in l:
        return 1
    if any(w in l for w in ("verhoog", "veroogd", "vorhoogd", "verhogd")):
        return 2
    return None


def haal_online(codes):
    grenzen = {}
    for code in codes:
        req = urllib.request.Request(URL.format(code=code), headers={"Accept": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                limits = json.load(r).get("limits") or []
        except (ValueError, OSError):
            continue
        waarden = [GEEN] * 5
        for lim in limits:
            k = klasse(lim.get("label", ""))
            if k == 0:
                if lim.get("to") is not None:
                    waarden[0] = int(lim["to"])
            elif k is not None and lim.get("from") is not None and waarden[k] is GEEN:
                waarden[k] = int(lim["from"])
        if any(w is not GEEN for w in waarden):
            grenzen[code] = waarden
    return grenzen


def lees_lijst(pad):
    grenzen = {}
    for regel in Path(pad).read_text().splitlines():
        if not regel.strip() or regel.startswith("#"):
            continue
        code, *w = regel.split()
        grenzen[code] = [GEEN if x == "X" else int(x) for x in w]
    return grenzen


def c(w):
    return "GEEN_GRENS" if w is GEEN else str(w)


def main():
    if len(sys.argv) > 1:
        grenzen = lees_lijst(sys.argv[1])
    else:
        codes = re.findall(r'\{"([^"]+)"', (ROOT / "include" / "stations.h").read_text())
        grenzen = haal_online(codes)
    regels = [
        "// Automatisch gegenereerd door tools/genereer_grenzen.py. Niet met de hand aanpassen.",
        "// Grenswaarden van Rijkswaterstaat (Waterinfo) in cm NAP; GEEN_GRENS = geen grens.",
        "// verlaagd is een ondergrens (alarm onder deze waarde), de rest bovengrenzen.",
        "#pragma once",
        "",
        "#include <stdint.h>",
        "",
        "constexpr int16_t GEEN_GRENS = INT16_MIN;",
        "",
        "struct Grenzen {",
        "  const char *code;",
        "  int16_t verlaagd, lichtVerhoogd, verhoogd, hoogwater, extreem;",
        "};",
        "",
        "static const Grenzen GRENZEN[] = {",
    ]
    for code in sorted(grenzen):
        w = grenzen[code]
        regels.append(f'  {{"{code}", {", ".join(c(x) for x in w)}}},')
    regels += ["};", "", "static const int AANTAL_GRENZEN = sizeof(GRENZEN) / sizeof(GRENZEN[0]);", ""]
    UITVOER.write_text("\n".join(regels))
    print(f"{len(grenzen)} meetpunten met grenzen naar {UITVOER}")


if __name__ == "__main__":
    main()
