#!/usr/bin/env python3
"""Header-afbeelding (5244 x 2950) met drie App Store-screenshots.

Gebruik: python3 tools/maak_header.py [screenshotmap] [uitvoer.png] [--zoek]
Standaard: appstore/screenshots -> appstore/header.png (vanuit ios/).
Met --zoek: afbeelding voor zoekresultaten (3840 x 2560, 3:2), alleen drie screenshots naast elkaar (hoofdscherm, zon en
maan, cursor op hoogwater), zonder tekst; standaard naar appstore/header-zoekresultaat.png.
Nodig: Pillow en het lettertype Inter (anders valt hij terug op DejaVu).
"""
import math, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ZOEK = "--zoek" in sys.argv
ARGS = [a for a in sys.argv[1:] if a != "--zoek"]
SRC = ARGS[0] if len(ARGS) > 0 else "appstore/screenshots"
OUT = ARGS[1] if len(ARGS) > 1 else ("appstore/header-zoekresultaat.png" if ZOEK else "appstore/header.png")
# Zoekresultaten: eigen 3:2-formaat (de universele 16:9 van 5244 x 2950 wordt daar sterk bijgesneden)
W, H = (3840, 2560) if ZOEK else (5244, 2950)
SHOTS = ["iphone-2-cursor-hoogwater.png", "iphone-1-hoofdscherm.png", "iphone-5-zon-en-maan.png"]

def font(names, size):
    for n in names:
        for d in ("/usr/share/fonts/opentype/inter/", "/Library/Fonts/", os.path.expanduser("~/Library/Fonts/")):
            p = os.path.join(d, n)
            if os.path.exists(p):
                return ImageFont.truetype(p, size)
    return ImageFont.truetype("DejaVuSans-Bold.ttf" if "Bold" in names[0] else "DejaVuSans.ttf", size)

# Achtergrond: verloop van nachtblauw naar zeeblauw
bg = Image.new("RGB", (W, H))
px = bg.load()
top, bot = (5, 12, 20), (10, 34, 54)
for y in range(H):
    t = y / (H - 1)
    c = tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3))
    for x in range(W):
        px[x, y] = c
img = bg.convert("RGBA")

# Vage getijdenlijnen op de achtergrond
waves = Image.new("RGBA", (W, H), (0, 0, 0, 0))
wd = ImageDraw.Draw(waves)
for k, (amp, y0, alpha, ph) in enumerate([(170, 2150, 38, 0.0), (130, 2380, 28, 1.3), (95, 2590, 20, 2.4)]):
    pts = [(x, y0 + amp * math.sin(2 * math.pi * x / 2600 + ph) + 0.35 * amp * math.sin(2 * math.pi * x / 1300 + ph * 2))
           for x in range(0, W + 20, 20)]
    wd.line(pts, fill=(56, 189, 248, alpha), width=10)
img = Image.alpha_composite(img, waves)

def phone(path, height):
    s = Image.open(path).convert("RGB")
    w = round(s.width * height / s.height)
    s = s.resize((w, height), Image.LANCZOS)
    r = int(w * 0.13)
    pad = int(w * 0.028)
    mask = Image.new("L", s.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, height - 1), r, fill=255)
    body = Image.new("RGBA", (w + 2 * pad, height + 2 * pad), (0, 0, 0, 0))
    d = ImageDraw.Draw(body)
    d.rounded_rectangle((0, 0, body.width - 1, body.height - 1), r + pad, fill=(22, 30, 38, 255),
                        outline=(70, 86, 100, 255), width=max(3, pad // 6))
    body.paste(s, (pad, pad), mask)
    return body

def place(ph, cx, cy):
    global img
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    m = Image.new("RGBA", ph.size, (0, 0, 0, 150))
    sh.paste(m, (cx - ph.width // 2 + 30, cy - ph.height // 2 + 60), ph)
    sh = sh.filter(ImageFilter.GaussianBlur(60))
    img = Image.alpha_composite(img, sh)
    img.alpha_composite(ph, (cx - ph.width // 2, cy - ph.height // 2))

if ZOEK:
    # Drie even grote screenshots met ronde hoeken, zoals in de zoekresultaten van de App Store
    h = 2340
    names = ["iphone-1-hoofdscherm.png", "iphone-5-zon-en-maan.png", "iphone-2-cursor-hoogwater.png"]
    w = round(1320 * h / 2868)
    gap = 110
    x = (W - (3 * w + 2 * gap)) // 2
    for n in names:
        s = Image.open(os.path.join(SRC, n)).convert("RGB").resize((w, h), Image.LANCZOS)
        mask = Image.new("L", s.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), int(w * 0.075), fill=255)
        ph = Image.new("RGBA", s.size, (0, 0, 0, 0))
        ph.paste(s, (0, 0), mask)
        ImageDraw.Draw(ph).rounded_rectangle((0, 0, w - 1, h - 1), int(w * 0.075), outline=(60, 76, 90, 255), width=5)
        place(ph, x + w // 2, H // 2)
        x += w + gap
    img.convert("RGB").save(OUT, optimize=True)
    print(OUT, img.size)
    sys.exit()

side_h, mid_h = 2100, 2450
place(phone(os.path.join(SRC, SHOTS[0]), side_h), 2460, H // 2 + 90)
place(phone(os.path.join(SRC, SHOTS[2]), side_h), 4680, H // 2 + 90)
place(phone(os.path.join(SRC, SHOTS[1]), mid_h), 3570, H // 2)

# Tekst links
d = ImageDraw.Draw(img)
x0 = 260
d.text((x0, 980), "Waterstand", font=font(["InterDisplay-Bold.otf", "Inter-Bold.otf"], 300), fill=(236, 242, 246))
d.text((x0, 1340), "Meting, verwachting en getij", font=font(["Inter-Medium.otf"], 112), fill=(56, 189, 248))
small = font(["Inter-Regular.otf"], 78)
for i, line in enumerate(["van het meetpunt bij jou in de buurt.", "Hoog- en laagwater, springtij en maan."]):
    d.text((x0, 1560 + i * 112), line, font=small, fill=(160, 176, 190))
d.text((x0, 2720), "Bron: Rijkswaterstaat", font=font(["Inter-Regular.otf"], 54), fill=(110, 126, 140))

img.convert("RGB").save(OUT, optimize=True)
print(OUT, img.size)
