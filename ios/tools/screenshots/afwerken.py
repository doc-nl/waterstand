#!/usr/bin/env python3
"""Werkt de schermafdrukken van screenshots.sh af: python3 afwerken.py <map met nl/ en en/>

- Alfakanaal eruit (de App Store weigert dat).
- iPad: de datum in de statusbalk weg (de simulator toont die altijd in het Engels) en het
  boogje rechtsonder waarmee iPadOS een venster vergroot. Elke rij krijgt de achtergrondkleur
  van een punt net naast het vlak. De app zelf wordt niet aangeraakt.
"""
import sys
from pathlib import Path

from PIL import Image

# iPad Pro 13 inch, 2064 x 2752: links, boven, rechts, onder, kolom met de achtergrondkleur
DATUM = (140, 14, 308, 50, 310)
BOOGJE = (2000, 2688, 2064, 2752, 1995)


def wis(im, vlak):
    x0, y0, x1, y1, bron = vlak
    for y in range(y0, y1):
        im.paste(im.getpixel((bron, y)), (x0, y, x1, y + 1))


for f in sorted(Path(sys.argv[1]).glob("*/*.png")):
    im = Image.open(f).convert("RGB")
    if f.name.startswith("ipad"):
        wis(im, DATUM)
        wis(im, BOOGJE)
    im.save(f)
    print(f, im.size)
