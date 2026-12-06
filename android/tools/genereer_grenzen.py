#!/usr/bin/env python3
"""Maakt Grenzen.java uit tools/grenzen.txt (grenswaarden van Rijkswaterstaat, zelfde bestand als iOS).

Gebruik: python3 tools/genereer_grenzen.py  (vanuit android/)
"""
import pathlib

here = pathlib.Path(__file__).resolve().parent
rows = []
for line in (here / "grenzen.txt").read_text(encoding="utf-8").splitlines():
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    code, *vals = line.split()
    assert len(vals) == 5, line
    rows.append((code, ["NONE" if v.upper() == "X" else str(int(v)) for v in vals]))

out = ["package io.github.docnl.waterstand;", "",
       "import java.util.HashMap;", "import java.util.Map;", "",
       "/**",
       " * Grenswaarden van Rijkswaterstaat (Waterinfo) in cm NAP, per meetpunt: verlaagd (ondergrens),",
       " * licht verhoogd, verhoogd, hoogwater/stormvloed en extreem hoogwater; NONE = geen grens.",
       " * Automatisch gegenereerd door tools/genereer_grenzen.py uit tools/grenzen.txt. Niet met de hand aanpassen.",
       " */",
       "final class Grenzen {",
       "    static final int NONE = Integer.MIN_VALUE;",
       "    private static final Map<String, int[]> ALL = new HashMap<>();", "",
       "    private Grenzen() {", "    }", "",
       "    /** Vijf grenzen (ondergrens, dan vier klassen), of null als er geen zijn. */",
       "    static int[] of(String code) {",
       "        return code == null ? null : ALL.get(code);",
       "    }", "",
       "    private static void put(String code, int... g) {",
       "        ALL.put(code, g);",
       "    }", "",
       "    static {"]
for code, vals in rows:
    out.append(f'        put("{code}", {", ".join(vals)});')
out += ["    }", "}", ""]
(here.parent / "app/src/main/java/io/github/docnl/waterstand/Grenzen.java").write_text("\n".join(out), encoding="utf-8")
print(len(rows), "meetpunten")
