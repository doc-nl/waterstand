#!/usr/bin/env python3
"""Vertalingen van de iOS- en Android-app: tabellen schrijven en controleren.

In de code staan alle teksten in het Nederlands: L("...") in iOS (Swift), L.t("...") in Android
(Java). De vertalingen staan per taal in vertalingen/<taal>.txt (Nederlandse regel, daaronder
"= vertaling"). Dit script
  1. zoekt alle teksten in de code van beide apps,
  2. schrijft per taal de tabellen ios/Waterstand/Taal+XX.swift en android/.../TaalXX.java
     (alleen de teksten die dat platform gebruikt),
  3. meldt teksten zonder vertaling en vertalingen die nergens meer gebruikt worden.

  python3 tools/vertalingen.py             # schrijven en controleren
  python3 tools/vertalingen.py --controleer  # alleen controleren (exitcode 1 als er iets ontbreekt)

Een taal toevoegen (bijvoorbeeld Duits): kopieer vertalingen/en.txt naar de.txt en vertaal de
"= "-regels, voeg de taal toe in Taal.swift (iOS) en Taal.java (Android), en draai dit script.
"""
import glob, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIT = r'"((?:[^"\\]|\\.)*)"'
JAVA_DIR = "android/app/src/main/java/io/github/docnl/waterstand"
# Teksten die via een variabele vertaald worden (L(naam)), dus niet letterlijk in de code staan.
EXTRA = {
    "ios": ["Rijn", "Maas", "Dienst der Hydrografie (NLLAT2018), publiek domein", "Vertrekken", "Aankomen om", "N", "NO", "O", "ZO", "Z", "ZW", "W", "NW", "noorden", "noordoosten", "oosten", "zuidoosten", "zuiden", "zuidwesten", "westen", "noordwesten"],
    "android": ["Rijn", "Maas", "Dienst der Hydrografie (NLLAT2018), publiek domein", "N", "NO", "O", "ZO", "Z", "ZW", "W", "NW", "noorden", "noordoosten", "oosten", "zuidoosten", "zuiden", "zuidwesten", "westen", "noordwesten"],
}


def unescape(s):
    s = re.sub(r'\\u\{([0-9A-Fa-f]+)\}', lambda m: chr(int(m.group(1), 16)), s)  # Swift
    s = re.sub(r'\\u([0-9A-Fa-f]{4})', lambda m: chr(int(m.group(1), 16)), s)      # Java
    return s.replace('\\"', '"').replace("\\\\", "\\")


def escape(s):
    return s.replace("\\", "\\\\").replace('"', '\\"')


def used(platform):
    if platform == "ios":
        files = glob.glob(f"{ROOT}/ios/Waterstand/*.swift") + glob.glob(f"{ROOT}/ios/WaterstandWidget/*.swift")
        pat = re.compile(r'(?<![\w.])L\(\s*' + LIT)
    else:
        files = glob.glob(f"{ROOT}/{JAVA_DIR}/*.java")
        pat = re.compile(r'\bL\.t\(\s*' + LIT)
    keys = {}
    for f in sorted(files):
        if os.path.basename(f).startswith("Taal"):
            continue
        for m in pat.finditer(open(f, encoding="utf-8").read()):
            if "\\(" in m.group(1):
                print(f"FOUT {os.path.relpath(f, ROOT)}: Swift-interpolatie in een sleutel: {m.group(1)[:60]}")
            keys.setdefault(unescape(m.group(1)), os.path.relpath(f, ROOT))
    for k in EXTRA[platform]:
        keys.setdefault(k, "(via variabele)")
    return keys


def read(path):
    tab, last = {}, None
    for n, line in enumerate(open(path, encoding="utf-8").read().split("\n"), 1):
        if not line.strip() or line.startswith("#"):
            continue
        if line.startswith("= "):
            if last is None:
                print(f"FOUT {path}:{n}: vertaling zonder Nederlandse regel")
                continue
            tab[last] = line[2:]
            last = None
        else:
            if last is not None:
                print(f"FOUT {path}:{n}: geen vertaling voor: {last[:60]}")
            last = line
    return tab


def swift(code, tab):
    lines = [f"// {code.upper()}-vertalingen van de app, sleutel = de Nederlandse tekst in de code.",
             f"// Automatisch gemaakt door tools/vertalingen.py uit vertalingen/{code}.txt. Niet met de hand aanpassen.",
             "", "extension Taal {", f"    static let tabel{code.upper()}: [String: String] = ["]
    lines += [f'        "{escape(k)}": "{escape(v)}",' for k, v in tab]
    lines += ["    ]", "}", ""]
    return "\n".join(lines)


def java(code, tab):
    cls = "Taal" + code.upper()
    lines = ["package io.github.docnl.waterstand;", "", "import java.util.HashMap;", "",
             f"/** {code.upper()}-vertalingen, sleutel = de Nederlandse tekst in de code. Automatisch gemaakt door",
             f" *  tools/vertalingen.py uit vertalingen/{code}.txt. Niet met de hand aanpassen. */",
             f"final class {cls} {{", f"    private {cls}() {{}}", "",
             "    static HashMap<String, String> tabel() {",
             f"        HashMap<String, String> t = new HashMap<>({len(tab) * 2});"]
    lines += [f'        t.put("{escape(k)}", "{escape(v)}");' for k, v in tab]
    lines += ["        return t;", "    }", "}", ""]
    return "\n".join(lines)


def main():
    write = "--controleer" not in sys.argv
    errors = 0
    platforms = {"ios": used("ios"), "android": used("android")}
    for path in sorted(glob.glob(f"{ROOT}/vertalingen/*.txt")):
        code = os.path.basename(path)[:-4]
        tab = read(path)
        for k, v in tab.items():
            for i in range(10):
                if (f"{{{i}}}" in k) != (f"{{{i}}}" in v):
                    print(f"{code}: {{{i}}} klopt niet in: {k[:70]}")
                    errors += 1
        allkeys = set()
        for platform, keys in platforms.items():
            allkeys |= set(keys)
            if len(keys) <= len(EXTRA[platform]):
                continue  # dit platform gebruikt nog geen vertalingen
            missing = [k for k in keys if k not in tab]
            print(f"{platform} {code}: {len(keys)} teksten, {len(missing)} zonder vertaling")
            for k in missing:
                print(f"  ontbreekt ({keys[k]}): {k}")
            errors += len(missing)
            rows = [(k, tab[k]) for k in sorted(keys) if k in tab]
            if write:
                if platform == "ios":
                    out = f"{ROOT}/ios/Waterstand/Taal+{code.upper()}.swift"
                    text = swift(code, rows)
                else:
                    out = f"{ROOT}/{JAVA_DIR}/Taal{code.upper()}.java"
                    text = java(code, rows)
                open(out, "w", encoding="utf-8").write(text)
        for k in tab:
            if k not in allkeys:
                print(f"{code}: niet (meer) gebruikt: {k[:80]}")
    sys.exit(1 if errors else 0)


main()
