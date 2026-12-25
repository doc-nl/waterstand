#!/usr/bin/env python3
"""Controleert dat firmware, Android-app en iOS-app dezelfde gegevens gebruiken:
meetpunten (code, naam, plaats, reeksen), grenzen van Rijkswaterstaat en testgegevens. Ook moeten ze hetzelfde versienummer hebben.

    python3 tools/controleer_samenhang.py

Geeft exit-code 1 bij een verschil. Werkt alleen met de standaardbibliotheek.
"""
import hashlib
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
JAVA = ROOT / "android/app/src/main/java/io/github/docnl/waterstand"
SWIFT = ROOT / "ios/Waterstand"
fouten = []


def lees(p):
    return (ROOT / p).read_text(encoding="utf-8")


def fout(msg):
    fouten.append(msg)
    print("VERSCHIL:", msg)


GEEN = None


def getal(s):
    s = s.strip()
    if s in ("GEEN_GRENS", "NONE", "x", "Grenzen.NONE"):
        return GEEN
    return int(s)


# ---- Meetpunten -------------------------------------------------------------------------
def vlaggen_c(s):
    f = 0
    f |= 1 if "ST_VERWACHTING" in s else 0
    f |= 2 if "ST_ASTRONOMISCH" in s else 0
    f |= 4 if "ST_GETIJ" in s else 0
    f |= 8 if "ST_ZEE" in s else 0
    f |= 16 if "ST_MSL" in s else 0
    return f


def vlaggen_java(s):
    s = s.strip()
    if s == "0":
        return 0
    return sum({"V": 1, "A": 2, "T": 4, "K": 8, "M": 16}[x.strip()] for x in s.split("|"))


stations = {}
pat_c = re.compile(r'^\s*\{"([^"]+)", "((?:[^"\\]|\\.)*)", ([-\d.]+)f, ([-\d.]+)f, ([^}]*)\},', re.M)
stations["firmware"] = {m[0]: (m[1], round(float(m[2]), 4), round(float(m[3]), 4), vlaggen_c(m[4]))
                        for m in pat_c.findall(lees("include/stations.h"))}
pat_j = re.compile(r'new Station\("([^"]+)", "((?:[^"\\]|\\.)*)", ([-\d.]+), ([-\d.]+), ([^,)]+)')
stations["android"] = {m[0]: (m[1], round(float(m[2]), 4), round(float(m[3]), 4), vlaggen_java(m[4]))
                       for m in pat_j.findall((JAVA / "Stations.java").read_text(encoding="utf-8"))}
pat_s = re.compile(r'^\s*s\("([^"]+)", "((?:[^"\\]|\\.)*)", ([-\d.]+), ([-\d.]+), (\d+)', re.M)
stations["ios"] = {m[0]: (m[1], round(float(m[2]), 4), round(float(m[3]), 4), int(m[4]))
                   for m in pat_s.findall((SWIFT / "Stations.swift").read_text(encoding="utf-8"))}

basis = stations["firmware"]
if len(basis) < 300:
    fout(f"firmware: maar {len(basis)} meetpunten gelezen (parser kapot?)")
for naam in ("android", "ios"):
    ander = stations[naam]
    for code in sorted(set(basis) - set(ander)):
        fout(f"meetpunt {code} ontbreekt in {naam}")
    for code in sorted(set(ander) - set(basis)):
        fout(f"meetpunt {code} staat in {naam} maar niet in de firmware")
    for code in sorted(set(basis) & set(ander)):
        if basis[code] != ander[code]:
            fout(f"meetpunt {code}: firmware {basis[code]} != {naam} {ander[code]}")

# ---- Grenzen ----------------------------------------------------------------------------
grenzen = {}
pat = re.compile(r'^\s*\{"([^"]+)", ([^}]+)\},', re.M)
grenzen["firmware"] = {m[0]: tuple(getal(x) for x in m[1].split(","))
                       for m in pat.findall(lees("include/grenzen.h"))}
pat = re.compile(r'put\("([^"]+)", ([^)]+)\);')
grenzen["android"] = {m[0]: tuple(getal(x) for x in m[1].split(","))
                      for m in pat.findall((JAVA / "Grenzen.java").read_text(encoding="utf-8"))}
pat = re.compile(r'^\s*"([^"]+)": \[([^\]]+)\],', re.M)
grenzen["ios"] = {m[0]: tuple(getal(x) for x in m[1].split(","))
                  for m in pat.findall((SWIFT / "Grenzen.swift").read_text(encoding="utf-8"))}
basis = grenzen["firmware"]
if len(basis) < 50:
    fout(f"firmware: maar {len(basis)} grenzen gelezen (parser kapot?)")
for naam in ("android", "ios"):
    if grenzen[naam] != basis:
        verschil = sorted(set(basis.items()) ^ set(grenzen[naam].items()))
        fout(f"grenzen {naam} wijken af van de firmware: {verschil[:5]}")
for code in basis:
    if code not in stations["firmware"]:
        fout(f"grenzen voor onbekend meetpunt {code}")

# Oude vier grenzen in Stations.java / Stations.swift moeten gelijk zijn aan Grenzen (zonder ondergrens)
pat_j4 = re.compile(r'new Station\("([^"]+)", "(?:[^"\\]|\\.)*", [-\d.]+, [-\d.]+, [^,)]+, ([-\d, ]+)\)')
for code, vals in pat_j4.findall((JAVA / "Stations.java").read_text(encoding="utf-8")):
    v = tuple(int(x) for x in vals.split(","))
    g = basis.get(code)
    verwacht = tuple(0 if x is GEEN else x for x in g[1:]) if g else None
    if v != verwacht:
        fout(f"Stations.java {code}: grenzen {v} != Grenzen {verwacht}")
pat_s4 = re.compile(r's\("([^"]+)", "(?:[^"\\]|\\.)*", [-\d.]+, [-\d.]+, \d+, \[([-\d, ]+)\]\)')
for code, vals in pat_s4.findall((SWIFT / "Stations.swift").read_text(encoding="utf-8")):
    v = tuple(int(x) for x in vals.split(","))
    g = basis.get(code)
    verwacht = tuple(0 if x is GEEN else x for x in g[1:]) if g else None
    if v != verwacht:
        fout(f"Stations.swift {code}: grenzen {v} != Grenzen {verwacht}")

# ---- NAP boven ALAT ---------------------------------------------------------------------
alat = {
    "firmware": re.findall(r'^  \{"([^"]+)", (\d+)\},', lees("include/alat.h"), re.M),
    "android": re.findall(r't\.put\("([^"]+)", (\d+)\);', (JAVA / "AlatTabel.java").read_text(encoding="utf-8")),
    "ios": re.findall(r'^\s*"([^"]+)": (\d+),', (SWIFT / "Alat.swift").read_text(encoding="utf-8"), re.M),
}
if len(alat["firmware"]) < 50 or not alat["firmware"] == alat["android"] == alat["ios"]:
    fout("de tabellen met NAP boven ALAT verschillen")

# ---- Bronbestanden en testgegevens --------------------------------------------------------
def md5(p):
    return hashlib.md5((ROOT / p).read_bytes()).hexdigest()


for kopie in ("android/tools/grenzen.txt", "ios/tools/grenzen.txt"):
    if md5(kopie) != md5("tools/grenzen.txt"):
        fout(f"{kopie} wijkt af van tools/grenzen.txt")
for f in sorted((ROOT / "test/fixtures").glob("*.json")):
    kopie = ROOT / "android/test/fixtures" / f.name
    if kopie.exists() and md5(kopie.relative_to(ROOT)) != md5(f.relative_to(ROOT)):
        fout(f"testgegevens {f.name} verschillen tussen firmware en Android")

# ---- Versienummer: firmware, iOS en Android gelijk ------------------------------------------------
gradle = lees("android/app/build.gradle")
bouw = lees("android/build.sh")
versies = {
    "firmware (versie.h)": set(re.findall(r'VERSIE "([^"]+)"', lees("include/versie.h"))),
    "iOS (project.pbxproj)": set(re.findall(r"MARKETING_VERSION = ([^;]+);", lees("ios/Waterstand.xcodeproj/project.pbxproj"))),
    "Android (build.gradle)": set(re.findall(r'versionName "([^"]+)"', gradle)),
    "Android (build.sh)": set(re.findall(r"VERSION_NAME:-([^}]+)}", bouw)),
    "iOS (Changelog.swift)": set(re.findall(r'Version\(name: "([^"]+)"', (SWIFT / "Changelog.swift").read_text(encoding="utf-8"))[:1]),
    "Android (Changelog.java)": set(re.findall(r'^\s*\{"([\d.]+)", ', (JAVA / "Changelog.java").read_text(encoding="utf-8"), re.M)[:1]),
}
if len(set().union(*versies.values())) != 1 or not all(versies.values()):
    fout("versienummers verschillen: " + ", ".join(f"{k} {'/'.join(sorted(v)) or 'niet gevonden'}" for k, v in versies.items()))
if re.findall(r"versionCode (\d+)", gradle) != re.findall(r"VERSION_CODE:-(\d+)}", bouw):
    fout("versiecode in build.gradle en build.sh verschilt")

# ---- Alleen https --------------------------------------------------------------------------
for p in list((ROOT / "src").glob("*.cpp")) + list(JAVA.glob("*.java")) + list(SWIFT.glob("*.swift")):
    for i, regel in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
        if re.search(r'"http://(?!www\.w3\.org|schemas\.android\.com)', regel):
            fout(f"{p.relative_to(ROOT)}:{i}: onversleutelde http-verbinding")

n = len(stations["firmware"])
print(f"{n} meetpunten en {len(grenzen['firmware'])} grenzen gelijk op firmware, Android en iOS"
      if not fouten else f"{len(fouten)} verschil(len) gevonden")
sys.exit(1 if fouten else 0)
