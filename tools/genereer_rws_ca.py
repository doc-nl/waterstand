#!/usr/bin/env python3
"""Maakt include/rws_ca.h en include/beacondb_ca.h: de rootcertificaten waarmee de firmware
de servers van Rijkswaterstaat en beaconDB (plek bepalen) controleert.

Gebruik: python3 tools/genereer_rws_ca.py [map-met-pem-bestanden]
Standaard /etc/ssl/certs (Debian/Ubuntu, de Mozilla-lijst). Op een Mac kun je de
certificaten ook van https://curl.se/ca/cacert.pem halen en eerst splitsen.

De server ddapi20-waterwebservices.rijkswaterstaat.nl gebruikt (december 2026) een
certificaat van "DigiCert G2 TLS EU RSA4096 SHA384 2022 CA1", dat onder
"DigiCert Global Root G2" valt. De andere roots staan erbij zodat een wissel naar
een nieuwere DigiCert-root of Let's Encrypt het scherm niet meteen stillegt.
api.beacondb.net gebruikt (december 2026) Let's Encrypt: YE2, ISRG Root YE, X2, X1.
"""
import pathlib
import subprocess
import sys

ROOTS = [
    "DigiCert_Global_Root_G2",       # huidige keten van RWS
    "DigiCert_Global_Root_G3",
    "DigiCert_TLS_RSA4096_Root_G5",
    "ISRG_Root_X1",                  # Let's Encrypt
]

BEACONDB_ROOTS = ["ISRG_Root_X1", "ISRG_Root_X2"]  # Let's Encrypt

src = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "/etc/ssl/certs")
include = pathlib.Path(__file__).resolve().parent.parent / "include"


def schrijf(bestand, server, naam, roots):
    lines = [
        "// Gegenereerd door tools/genereer_rws_ca.py; niet met de hand aanpassen.",
        "// Rootcertificaten (PEM) waarmee de firmware de HTTPS-verbinding met",
        f"// {server} controleert.",
        "#pragma once",
        "",
        f"static const char {naam}[] =",
    ]
    for root in roots:
        pem = (src / f"{root}.pem").read_text().strip()
        info = subprocess.run(
            ["openssl", "x509", "-noout", "-subject", "-enddate", "-fingerprint", "-sha256"],
            input=pem, capture_output=True, text=True, check=True).stdout.strip().splitlines()
        for i in info:
            lines.append(f"    // {i}")
        for p in pem.splitlines():
            lines.append(f'    "{p}\\n"')
    lines[-1] += ";"
    (include / bestand).write_text("\n".join(lines) + "\n")
    print(f"{include / bestand}: {len(roots)} certificaten")


schrijf("rws_ca.h", "Rijkswaterstaat", "RWS_ROOT_CA", ROOTS)
schrijf("beacondb_ca.h", "beaconDB", "BEACONDB_ROOT_CA", BEACONDB_ROOTS)
