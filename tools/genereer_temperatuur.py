#!/usr/bin/env python3
"""Genereer include/temperatuur.h uit tools/temperatuur_2026-12-06.json.

    python3 tools/genereer_temperatuur.py

De invoer is de lijst meetpunten van Rijkswaterstaat die op 6 december 2026 live de
watertemperatuur (grootheid T, oppervlaktewater) leverden, zoals ook de iOS-app die
gebruikt (ios/Waterstand/TempStations.swift). Velden: [code, naam, lat, lon].
"""
import json
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
UITVOER = TOOLS.parent / "include" / "temperatuur.h"


def main():
    rijen = json.loads((TOOLS / "temperatuur_2026-12-06.json").read_text())
    regels = [
        "// Automatisch gegenereerd door tools/genereer_temperatuur.py. Niet met de hand aanpassen.",
        f"// Meetpunten met live watertemperatuur ({len(rijen)} stuks, 6 december 2026).",
        "#pragma once",
        "",
        "struct TempStation {",
        "  const char *code;",
        "  const char *naam;",
        "  float lat;",
        "  float lon;",
        "};",
        "",
        "static const TempStation TEMP_STATIONS[] = {",
    ]
    for code, naam, lat, lon in sorted(rijen):
        naam = naam.replace('"', "'")
        regels.append(f'  {{"{code}", "{naam}", {lat:.4f}f, {lon:.4f}f}},')
    regels += [
        "};",
        "",
        "static const int AANTAL_TEMP_STATIONS = sizeof(TEMP_STATIONS) / sizeof(TEMP_STATIONS[0]);",
        "",
    ]
    UITVOER.write_text("\n".join(regels))
    print(f"{len(rijen)} meetpunten geschreven naar {UITVOER}")


if __name__ == "__main__":
    main()
