#!/usr/bin/env python3
"""Genereer Waterstand/Stations.swift uit de meetpuntenlijst van de Android-app.

    python3 ios/tools/genereer_stations.py

Leest android/app/src/main/java/io/github/docnl/waterstand/Stations.java (zelf gemaakt door
android/tools/genereer_stations.py) en schrijft dezelfde meetpunten, vlaggen en grenzen
als Swift. Zo blijven de app voor Android en voor iOS gelijk.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BRON = ROOT / "android/app/src/main/java/io/github/docnl/waterstand/Stations.java"
UIT = ROOT / "ios/Waterstand/Stations.swift"

RIJ = re.compile(r'new Station\("([^"]+)", "((?:[^"\\]|\\.)*)", ([-\d.]+), ([-\d.]+), ([^,)]+)((?:, -?\d+)*)\)')
VLAG = {"V": 1, "A": 2, "T": 4, "K": 8, "M": 16, "0": 0}


def main():
    rijen = []
    for m in RIJ.finditer(BRON.read_text(encoding="utf-8")):
        code, naam, lat, lon, vlaggen, grenzen = m.groups()
        flags = sum(VLAG[v.strip()] for v in vlaggen.split("|"))
        g = [int(x) for x in grenzen.split(",") if x.strip()]
        naam = naam.replace('\\"', '"')
        swift_naam = '"' + naam.replace("\\", "\\\\").replace('"', '\\"') + '"'
        gr = ", [" + ", ".join(map(str, g)) + "]" if len(g) == 4 else ""
        rijen.append(f'        s("{code}", {swift_naam}, {lat}, {lon}, {flags}{gr}),')
    if len(rijen) < 100:
        raise SystemExit(f"maar {len(rijen)} meetpunten gevonden in {BRON}")
    tekst = (
        "// Meetpunten van Rijkswaterstaat met een gemeten waterhoogte t.o.v. NAP ("
        + str(len(rijen))
        + " stuks), met\n// welke andere reeksen ze leveren (1 = verwachting, 2 = astronomisch,"
        " 4 = getijstation) en de\n// grenswaarden van Waterinfo (licht verhoogd, verhoogd, hoogwater,"
        " extreem; 0 = geen).\n// Automatisch gegenereerd door ios/tools/genereer_stations.py."
        " Niet met de hand aanpassen.\n\nextension Stations {\n"
        "    static let nl: [Station] = [\n" + "\n".join(rijen) + "\n    ]\n}\n"
    )
    UIT.write_text(tekst, encoding="utf-8")
    print(f"{len(rijen)} meetpunten naar {UIT}")


if __name__ == "__main__":
    main()
