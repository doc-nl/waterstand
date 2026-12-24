#!/usr/bin/env python3
"""Afbeelding voor de zoekresultaten van de App Store (3840 x 2560): drie iPhone-schermafdrukken naast elkaar.

Gebruik: python3 tools/maak_zoekafbeelding.py <map met iphone-*.png van één taal> <uitvoer.png>
Eerst screenshots.sh en afwerken.py draaien. Nodig: Pillow.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

W, H = 3840, 2560
NAMEN = ["iphone-01-hoofdscherm.png", "iphone-03-getijkalender.png", "iphone-02-cursor-hoogwater.png"]
bron, uit = sys.argv[1:3]

# Achtergrond: verloop van nachtblauw naar zeeblauw
verloop = Image.new("RGB", (1, H))
for y in range(H):
    t = y / (H - 1)
    verloop.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip((5, 12, 20), (10, 34, 54))))
beeld = verloop.resize((W, H))

h = 2340
w = round(1320 * h / 2868)
tussen = 110
r = round(w * 0.075)
x0 = (W - (3 * w + 2 * tussen)) // 2
y0 = (H - h) // 2
plekken = [x0 + i * (w + tussen) for i in range(3)]

schaduw = Image.new("L", (W // 4, H // 4), 0)
d = ImageDraw.Draw(schaduw)
for x in plekken:
    d.rounded_rectangle([v // 4 for v in (x + 30, y0 + 60, x + 30 + w, y0 + 60 + h)], r // 4, fill=150)
beeld.paste((0, 0, 0), (0, 0), schaduw.filter(ImageFilter.GaussianBlur(15)).resize((W, H)))

masker = Image.new("L", (w, h), 0)
ImageDraw.Draw(masker).rounded_rectangle((0, 0, w - 1, h - 1), r, fill=255)
d = ImageDraw.Draw(beeld)
for x, naam in zip(plekken, NAMEN):
    s = Image.open(os.path.join(bron, naam)).convert("RGB").resize((w, h), Image.LANCZOS)
    beeld.paste(s, (x, y0), masker)
    d.rounded_rectangle((x, y0, x + w - 1, y0 + h - 1), r, outline=(60, 76, 90), width=5)
beeld.save(uit)
print(uit, beeld.size)
