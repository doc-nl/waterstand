#!/usr/bin/env python3
"""Maakt include/plaatsenlijst.h: Nederlandse plaatsen met coördinaten, om je plaats op naam te kiezen.

Bron: GeoNames (https://www.geonames.org, CC BY 4.0), uitgave cities500 (plaatsen vanaf
ongeveer 500 inwoners). Het bestand komt uit het Python-pakket geonamescache:

    pip download --no-deps geonamescache==3.0.2
    unzip geonamescache-3.0.2-py3-none-any.whl 'geonamescache/data/cities500.json'
    python3 tools/genereer_plaatsen.py geonamescache/data/cities500.json
"""
import json
import pathlib
import re
import sys
import unicodedata

PROVINCIES = {"01": "Dr", "02": "Fr", "03": "Gld", "04": "Gr", "05": "Lb", "06": "NB", "07": "NH", "09": "Ut",
              "10": "Zld", "11": "ZH", "15": "Ov", "16": "Fl"}
NAMEN = {"The Hague": "Den Haag"}  # Engelse naam in GeoNames
# Andere namen waarop je ook kunt zoeken (naast de Nederlandse/Friese namen in Friesland)
OOK = {"Den Haag": ["'s-Gravenhage"], "'s-Hertogenbosch": ["Den Bosch"],
       "Leeuwarden": ["Ljouwert"], "Drachten": [], "Heerenveen": ["It Hearrenfean"], "Sneek": ["Snits"],
       "Harlingen": ["Harns"], "Franeker": ["Frjentsjer"], "Damwâld": ["Damwoude"]}


def sleutel(naam):
    """Zelfde vereenvoudiging als plaatsen::normalize in src/plaatsen.cpp."""
    plat = unicodedata.normalize("NFKD", naam)
    return re.sub(r"[^a-z0-9]", "", "".join(t for t in plat if not unicodedata.combining(t)).lower())


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    alles = json.load(open(sys.argv[1], encoding="utf-8"))
    rijen, gezien = [], []
    for v in sorted(alles.values(), key=lambda v: (-v["population"], v["name"], v["geonameid"])):
        if v["countrycode"] != "NL" or v["admin1code"] not in PROVINCIES:
            continue
        naam = NAMEN.get(v["name"], v["name"])
        naam = re.sub(r"^(s|t)(?=[- ])", r"'\1", naam)  # "t Harde" mist de apostrof
        prov = PROVINCIES[v["admin1code"]]
        lat, lon = v["latitude"], v["longitude"]
        # Zelfde naam in dezelfde provincie: alleen de grootste, anders zijn ze niet te onderscheiden
        if (naam, prov) in gezien:
            continue
        gezien.append((naam, prov))
        ook = list(OOK.get(naam, []))
        if prov == "Fr" and naam not in OOK:
            for a in v["alternatenames"]:
                if all(ord(t) < 0x180 for t in a) and len(a) > 3 and a[0].isupper() and "'" not in a \
                        and sleutel(a) not in [sleutel(x) for x in [naam] + ook]:
                    ook.append(a)
        rijen.append((naam, prov, lat, lon, "|".join(ook)))
    uit = ["// Automatisch gegenereerd door tools/genereer_plaatsen.py. Niet met de hand aanpassen.",
           f"// {len(rijen)} Nederlandse plaatsen, grootste eerst. Bron: GeoNames (geonames.org), CC BY 4.0.",
           "#pragma once", "", "struct Plaats {", "  const char *naam;",
           "  const char *provincie;  // afkorting: plaatsnamen komen soms vaker voor",
           "  float lat;", "  float lon;",
           '  const char *ook;  // andere namen om op te zoeken, gescheiden door "|"', "};", "",
           "static const Plaats PLAATSEN[] = {"]
    for naam, prov, lat, lon, ook in rijen:
        uit.append(f"  {{{json.dumps(naam, ensure_ascii=False)}, \"{prov}\", {lat:.4f}f, {lon:.4f}f, "
                   f"{json.dumps(ook, ensure_ascii=False)}}},")
    uit += ["};", "", "static const int AANTAL_PLAATSEN = sizeof(PLAATSEN) / sizeof(PLAATSEN[0]);", ""]
    doel = pathlib.Path(__file__).resolve().parent.parent / "include" / "plaatsenlijst.h"
    doel.write_text("\n".join(uit), encoding="utf-8")
    print(f"{len(rijen)} plaatsen geschreven naar {doel}")


if __name__ == "__main__":
    main()
