#!/usr/bin/env python3
"""Genereer Waterstand/Alat.swift (ook Android AlatTabel.java en firmware include/alat.h): per meetpunt hoeveel NAP boven ALAT ligt.

    python3 ios/tools/genereer_alat.py            # haalt de waarden op (internet nodig)
    python3 ios/tools/genereer_alat.py --gml F    # leest het hele raster uit een gedownload GML-bestand
    python3 ios/tools/genereer_alat.py --csv F    # gebruikt een eerder gemaakte CSV

ALAT (Approximate Lowest Astronomical Tide, tot 2026 LAT) is het vlak waarop de dieptes in de
zeekaarten van kust, Waddenzee en Zeeuwse wateren staan. Rijkswaterstaat levert geen
waterhoogte t.o.v. ALAT; de omrekening komt van de Dienst der Hydrografie (model NLLAT2018,
publiek domein): een raster van punten met "NAP boven LAT" in meters, via
https://inspire.bathy.online/geoserver/NAP_LAT/wfs (laag NAP_LAT:OF.MultiPointObservation).

Per meetpunt uit Stations.swift nemen we het dichtstbijzijnde rasterpunt, binnen 1 km. Mee doen:
- getijstations (vlag 4) met een verschil van minstens 50 cm;
- EXTRA: meetpunten zonder astronomisch getij bij Rijkswaterstaat die wel aan getijwater liggen;
- RIVIER: getijrivieren met minder dan 50 cm verschil (keuze van Marc, 22 dec 2026).

Nooit: meetpunten die t.o.v. MSL meten (vlag 16) en meetpunten achter een sluis of dam. Bij die
laatste hoort het rasterpunt bij het getijwater aan de andere kant (Delfzijl Oude Eemskanaal,
IJmuiden noordersluis oost, Brouwersdam spuisluis binnen). Op Moerdijk, Hellevoetsluis, Willemstad,
Werkendam en Keizersveer is het verschil 0 cm.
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
UIT_FIRMWARE = ROOT / "include/alat.h"
CSV_UIT = ROOT / "ios/tools/nap_alat.csv"
WFS = ("https://inspire.bathy.online/geoserver/NAP_LAT/wfs?service=WFS&version=2.0.0&request=GetFeature"
       "&typeNames=NAP_LAT:OF.MultiPointObservation&outputFormat=application/json"
       "&bbox={},{},{},{},urn:ogc:def:crs:EPSG::4326")
RIJ = re.compile(r's\("([^"]+)", "((?:[^"\\]|\\.)*)", ([-\d.]+), ([-\d.]+), (\d+)')
GML_RIJ = re.compile(r"<\w+:Latitude>([-\d.]+)</\w+:Latitude>\s*<\w+:Longitude>([-\d.]+)</\w+:Longitude>"
                     r"\s*<\w+:Height>([-\d.eE]+)</")
MIN_CM, MAX_KM = 50, 1.0

EXTRA = {
    "borssele", "breskens.handelshaven", "brouwersdam.spui.buiten.schuif2", "brouwershavensche.gat.08",
    "bruinisse.krammersluis.oosterschelde.2", "cadzand.1", "dantziggat.pietscheveplaat.zuid",
    "denhelder.veersteiger", "holwerd.vaargeul", "ijmuiden.noordersluis.west", "maasvlakte.europahaven",
    "rilland.bathsespuisluis.buiten", "rotterdam.ijzerwerkerkade", "termunterzijl.waddenzee",
    "terneuzen.westsluis.buiten", "uithuizerwad",
}
RIVIER = {
    "dordrecht.oudemaas.benedenmerwede", "heinenoord.goidschalxoord", "krimpenaandeijssel.hollandscheijssel",
    "krimpenaandelek.lek", "schoonhoven",
}


def stations():
    for m in RIJ.finditer(STATIONS.read_text(encoding="utf-8")):
        code, naam, lat, lon, flags = m.groups()
        yield code, naam, float(lat), float(lon), int(flags)


def wfs_points(lat, lon):
    d = 0.04
    url = WFS.format(lat - d, lon - d * 1.6, lat + d, lon + d * 1.6)
    with urllib.request.urlopen(url, timeout=30) as r:
        feats = json.load(r)["features"]
    return [(p["Latitude"], p["Longitude"], p["Height"]) for p in (f["properties"] for f in feats)]


def gml_points(path):
    text = Path(path).read_text(encoding="utf-8-sig")
    points = [tuple(map(float, m.groups())) for m in GML_RIJ.finditer(text)]
    if not points:
        sys.exit(f"Geen rasterpunten gevonden in {path}")
    return points


def nearest(points, lat, lon):
    """(cm, km) van het dichtstbijzijnde rasterpunt, of None zonder punten."""
    best = None
    for plat, plon, height in points:
        km = math.hypot((plat - lat) * 111.2, (plon - lon) * 111.2 * math.cos(math.radians(lat)))
        if best is None or km < best[1]:
            best = (round(height * 100), km)
    return best


def meedoen(code, cm, km):
    return km <= MAX_KM and (cm >= MIN_CM or code in RIVIER)


def main():
    rows = []
    if "--csv" in sys.argv:
        with open(sys.argv[sys.argv.index("--csv") + 1], encoding="utf-8") as f:
            for r in csv.DictReader(f, delimiter=";"):
                rows.append((r["code"], r["naam"], int(r["cm"]), float(r["km"])))
    else:
        raster = gml_points(sys.argv[sys.argv.index("--gml") + 1]) if "--gml" in sys.argv else None
        for code, naam, lat, lon, flags in stations():
            if flags & 16 or not (flags & 4 or code in EXTRA):
                continue
            b = nearest(raster or wfs_points(lat, lon), lat, lon)
            if b:
                rows.append((code, naam, b[0], round(b[1], 2)))
                print(f"{code}: {b[0]} cm ({b[1]:.2f} km)")
        with open(CSV_UIT, "w", encoding="utf-8", newline="") as f:
            w = csv.writer(f, delimiter=";")
            w.writerow(["code", "naam", "cm", "km"])
            w.writerows(rows)
    keep = sorted((r for r in rows if meedoen(r[0], r[2], r[3])), key=lambda r: r[0])
    ontbreekt = (EXTRA | RIVIER) - {r[0] for r in keep}
    if ontbreekt:
        sys.exit(f"Geen bruikbare waarde voor: {', '.join(sorted(ontbreekt))}")
    regels = "\n".join(f'        "{c}": {cm},' for c, _, cm, _ in keep)
    UIT.write_text(
        "import Foundation\n\n"
        "// NAP boven ALAT in cm voor " + str(len(keep)) + " meetpunten aan zee, in de Waddenzee, de Zeeuwse\n"
        "// wateren, de Nieuwe Waterweg en op de getijrivieren. Bron: Dienst der Hydrografie, NLLAT2018 (publiek domein).\n"
        "// Automatisch gegenereerd door ios/tools/genereer_alat.py. Niet met de hand aanpassen.\n\n"
        "extension Alat {\n    static let napBovenAlat: [String: Int] = [\n" + regels + "\n    ]\n}\n",
        encoding="utf-8")
    java = "\n".join(f'        t.put("{c}", {cm});' for c, _, cm, _ in keep)
    UIT_ANDROID.write_text(
        "package io.github.docnl.waterstand;\n\nimport java.util.HashMap;\n\n"
        "/**\n * NAP boven ALAT in cm voor " + str(len(keep)) + " meetpunten aan zee, in de Waddenzee, de Zeeuwse\n"
        " * wateren, de Nieuwe Waterweg en op de getijrivieren. Bron: Dienst der Hydrografie, NLLAT2018 (publiek domein).\n"
        " * Automatisch gegenereerd door ios/tools/genereer_alat.py. Niet met de hand aanpassen.\n */\n"
        "final class AlatTabel {\n    private AlatTabel() {}\n\n"
        "    static HashMap<String, Integer> tabel() {\n        HashMap<String, Integer> t = new HashMap<>(" + str(len(keep) * 2) + ");\n"
        + java + "\n        return t;\n    }\n}\n",
        encoding="utf-8")
    c = "\n".join(f'  {{"{code}", {cm}}},' for code, _, cm, _ in keep)
    UIT_FIRMWARE.write_text(
        "// NAP boven ALAT in cm voor " + str(len(keep)) + " meetpunten aan zee, in de Waddenzee, de Zeeuwse\n"
        "// wateren, de Nieuwe Waterweg en op de getijrivieren. Bron: Dienst der Hydrografie, NLLAT2018 (publiek domein).\n"
        "// Automatisch gegenereerd door ios/tools/genereer_alat.py. Niet met de hand aanpassen.\n#pragma once\n\n"
        "#include <stdint.h>\n\nstruct NapBovenAlat {\n  const char *code;\n  int16_t cm;\n};\n\n"
        "static const NapBovenAlat NAP_BOVEN_ALAT[] = {\n" + c + "\n};\n",
        encoding="utf-8")
    print(f"{len(keep)} meetpunten naar {UIT}, {UIT_ANDROID} en {UIT_FIRMWARE}")


if __name__ == "__main__":
    main()
