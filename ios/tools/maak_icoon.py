#!/usr/bin/env python3
"""Maak het app-icoon (1024x1024) met dezelfde tekening als het Android-icoon.

    python3 ios/tools/maak_icoon.py
"""
from pathlib import Path
from PIL import Image, ImageDraw

UIT = Path(__file__).resolve().parents[1] / "Waterstand/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
S = 4096          # tekenen op 4x en verkleinen voor gladde randen
K = S / 72.0      # het Android-icoon is 108 eenheden, waarvan 72 zichtbaar (18..90)


def p(x, y):
    return ((x - 18) * K, (y - 18) * K)


def cubic(a, b, c, d, n=64):
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        pts.append(tuple(u**3 * a[k] + 3 * u * u * t * b[k] + 3 * u * t * t * c[k] + t**3 * d[k] for k in (0, 1)))
    return pts


def main():
    img = Image.new("RGB", (S, S), (6, 16, 24))
    d = ImageDraw.Draw(img, "RGBA")
    meting = cubic((26, 46), (32, 46), (36, 66), (44, 66)) + cubic((44, 66), (49, 66), (52, 58), (54, 54))[1:]
    verwachting = cubic((54, 54), (57, 48), (62, 40), (68, 40)) + cubic((68, 40), (74, 40), (78, 50), (82, 56))[1:]
    # vlak onder de meting
    d.polygon([p(*q) for q in meting] + [p(54, 78), p(26, 78)], fill=(56, 189, 248, 0x33))
    # nullijn
    d.line([p(26, 78), p(82, 78)], fill=(58, 84, 102), width=int(1.5 * K))

    def stroke(pts, color, w):
        # ronde pen: dicht op elkaar gestempelde schijfjes langs de lijn
        r = w * K / 2
        xy = [p(*q) for q in pts]
        for (x1, y1), (x2, y2) in zip(xy, xy[1:]):
            n = max(1, int(((x2 - x1) ** 2 + (y2 - y1) ** 2) ** 0.5 / 4))
            for i in range(n + 1):
                x, y = x1 + (x2 - x1) * i / n, y1 + (y2 - y1) * i / n
                d.ellipse([x - r, y - r, x + r, y + r], fill=color)

    stroke(verwachting, (255, 122, 89), 4)
    stroke(meting, (56, 189, 248), 5)
    x, y = p(54, 54)
    r = 4 * K
    d.ellipse([x - r, y - r, x + r, y + r], fill=(234, 242, 246))
    img.resize((1024, 1024), Image.LANCZOS).save(UIT)
    print("icoon geschreven:", UIT)


if __name__ == "__main__":
    main()
