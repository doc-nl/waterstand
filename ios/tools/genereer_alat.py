#!/usr/bin/env python3
"""Genereer Waterstand/Alat.swift (en Android AlatTabel.java): per getijmeetpunt hoeveel NAP boven ALAT ligt.

    python3 ios/tools/genereer_alat.py            # haalt de waarden op (internet nodig)
    python3 ios/tools/genereer_alat.py --csv F    # gebruikt een eerder opgehaalde CSV

ALAT (Approximate Lowest Astronomical Tide, tot 2026 LAT) is het vlak waarop de dieptes in de
zeekaarten van kust, Waddenzee en Zeeuwse wateren staan. Rijkswaterstaat levert geen
waterhoogte t.o.v. ALAT; de omrekening komt van de Dienst der Hydrografie (model NLLAT2018,
publiek domein): een raster van punten met "NAP boven LAT" in meters, via
https://inspire.bathy.online/geoserver/NAP_LAT/wfs (laag NAP_LAT:OF.MultiPointObservation).

Per meetpunt uit Stations.swift nemen we het dichtstbijzijnde rasterpunt. Alleen
getijstations (vlag 4) die t.o.v. NAP meten (geen vlag 16, MSL), met een rasterpunt binnen
1 km en een verschil van minstens 50 cm. Op de rivieren (Dordrecht 6 cm, Moerdijk 0 cm) zegt
ALAT niets en blijft NAP het juiste niveau.
"""
import csv
import json
import math
import re
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STATIONS = ROOT / "ios/Waterstand/Stations.swift"
UIT = ROOT / "ios/Waterstand/Alat.swift"
UIT_ANDROID = ROOT / "android/app/src/main/java/io/github/docnl/waterstand/AlatTabel.java"
CSV_UIT = ROOT / "ios/tools/nap_alat.csv"
WFS = ("https://inspire.bathy.online/geoserver/NAP_LAT/wfs?service=WFS&version=2.0.0&request=GetFeature"
       "&typeNames=NAP_LAT:OF.MultiPointObservation&outputFormat=application/json"
       "&bbox={},{},{},{},urn:ogc:def:crs:EPSG::4326")
RIJ = re.compile(r's\("([^"]+)", "((?:[^"\\]|\\.)*)", ([-\d.]+), ([-\d.]+), (\d+)')
MIN_CM, MAX_KM = 50, 1.0


def stations():
    for m in RIJ.finditer(STATIONS.read_text(encoding="utf-8")):
        code, naam, lat, lon, flags = m.groups()
        yield code, naam, float(lat), float(lon), int(flags)


def nearest(lat, lon):
    d = 0.04
    url = WFS.format(lat - d, lon - d * 1.6, lat + d, lon + d * 1.6)
    with urllib.request.urlopen(url, timeout=30) as r:
        feats = json.load(r)["features"]
    best = None
    for f in feats:
        p = f["properties"]
        km = math.hypot((p["Latitude"] - lat) * 111.2, (p["Longitude"] - lon) * 111.2 * math.cos(math.radians(lat)))
        if best is None or km < best[1]:
            best = (round(p["Height"] * 100), km)
    return best


def main():
    rows = []
    if "--csv" in sys.argv:
        with open(sys.argv[sys.argv.index("--csv") + 1], encoding="utf-8") as f:
            for r in csv.DictReader(f, delimiter=";"):
                rows.append((r["code"], r["naam"], int(r["cm"]), float(r["km"])))
    else:
        for code, naam, lat, lon, flags in stations():
            if not flags & 4 or flags & 16:
                continue
            b = nearest(lat, lon)
            if b:
                rows.append((code, naam, b[0], round(b[1], 2)))
                print(f"{code}: {b[0]} cm ({b[1]:.2f} km)")
        with open(CSV_UIT, "w", encoding="utf-8", newline="") as f:
            w = csv.writer(f, delimiter=";")
            w.writerow(["code", "naam", "cm", "km"])
            w.writerows(rows)
    keep = sorted((r for r in rows if r[2] >= MIN_CM and r[3] <= MAX_KM), key=lambda r: r[0])
    regels = "\n".join(f'        "{c}": {cm},' for c, _, cm, _ in keep)
    UIT.write_text(
        "import Foundation\n\n"
        "// NAP boven ALAT in cm voor " + str(len(keep)) + " getijmeetpunten aan zee, in de Waddenzee, de\n"
        "// Zeeuwse wateren en de Nieuwe Waterweg. Bron: Dienst der Hydrografie, NLLAT2018 (publiek domein).\n"
        "// Automatisch gegenereerd door ios/tools/genereer_alat.py. Niet met de hand aanpassen.\n\n"
        "extension Alat {\n    static let napBovenAlat: [String: Int] = [\n" + regels + "\n    ]\n}\n",
        encoding="utf-8")
    java = "\n".join(f'        t.put("{c}", {cm});' for c, _, cm, _ in keep)
    UIT_ANDROID.write_text(
        "package io.github.docnl.waterstand;\n\nimport java.util.HashMap;\n\n"
        "/**\n * NAP boven ALAT in cm voor " + str(len(keep)) + " getijmeetpunten aan zee, in de Waddenzee, de Zeeuwse\n"
        " * wateren en de Nieuwe Waterweg. Bron: Dienst der Hydrografie, NLLAT2018 (publiek domein).\n"
        " * Automatisch gegenereerd door ios/tools/genereer_alat.py. Niet met de hand aanpassen.\n */\n"
        "final class AlatTabel {\n    private AlatTabel() {}\n\n"
        "    static HashMap<String, Integer> tabel() {\n        HashMap<String, Integer> t = new HashMap<>(" + str(len(keep) * 2) + ");\n"
        + java + "\n        return t;\n    }\n}\n",
        encoding="utf-8")
    print(f"{len(keep)} meetpunten naar {UIT} en {UIT_ANDROID}")


if __name__ == "__main__":
    main()
