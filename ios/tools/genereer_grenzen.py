#!/usr/bin/env python3
"""Genereer Waterstand/Grenzen.swift uit tools/grenzen.txt.

    python3 ios/tools/genereer_grenzen.py

tools/grenzen.txt is dezelfde lijst als in de firmware (tools/grenzen.txt, opgehaald van
waterinfo.rws.nl met tools/genereer_grenzen.py daar): per regel de code en vijf waarden in
cm NAP: verlaagd (ondergrens), licht verhoogd, verhoogd, hoogwater/stormvloed, extreem.
X = geen grens.
"""
from pathlib import Path

IOS = Path(__file__).resolve().parents[1]
BRON = IOS / "tools/grenzen.txt"
UIT = IOS / "Waterstand/Grenzen.swift"


def main():
    rijen = []
    for regel in BRON.read_text(encoding="utf-8").splitlines():
        regel = regel.strip()
        if not regel or regel.startswith("#"):
            continue
        delen = regel.split()
        code, waarden = delen[0], delen[1:]
        if len(waarden) != 5:
            raise SystemExit(f"regel zonder vijf waarden: {regel}")
        vals = ", ".join("x" if w.upper() == "X" else str(int(w)) for w in waarden)
        rijen.append(f'        "{code}": [{vals}],')
    tekst = (
        "// Grenswaarden van Rijkswaterstaat (Waterinfo) in cm NAP, per meetpunt: verlaagd (ondergrens),\n"
        "// licht verhoogd, verhoogd, hoogwater/stormvloed en extreem hoogwater; x = geen grens.\n"
        "// Automatisch gegenereerd door ios/tools/genereer_grenzen.py. Niet met de hand aanpassen.\n\n"
        "private let x = Grenzen.geen\n\n"
        "extension Grenzen {\n"
        "    static let all: [String: [Int]] = [\n" + "\n".join(rijen) + "\n    ]\n}\n"
    )
    UIT.write_text(tekst, encoding="utf-8")
    print(f"{len(rijen)} meetpunten met grenzen naar {UIT}")


if __name__ == "__main__":
    main()
