#!/usr/bin/env python3
"""Header voor de productpagina (5244 x 2950, universeel): het echte getij van Hoek van Holland,
do 26 november 2026 (springtij), 24 uur terug en 24 uur vooruit, zonder tekst.

Alles wat ertoe doet staat in het midden (het "nu"-punt en de maan), zodat het bijsnijden per
toestel (iPhone, breed, iPad) niets belangrijks afkapt; links en rechts loopt het getij gewoon door.

Gebruik (vanuit ios/): python3 tools/maak_header_getij.py [uitvoer.png]
Maakt appstore/header.svg en, als Playwright (Node) er is, appstore/header.png.
"""
import json, os, subprocess, sys

W, H = 5244, 2950
OUT = sys.argv[1] if len(sys.argv) > 1 else "appstore/header.png"
SVG = os.path.splitext(OUT)[0] + ".svg"
d = json.load(open(os.path.join(os.path.dirname(__file__), "header_getij_hvh_2026-11-26.json")))
NOW = 144                       # index van 9:40
DX = W / 288                    # 48 uur over de hele breedte
TOP_CM, BOT_CM = 160, -110
Y_TOP, Y_BOT = 700, 1660        # veilige zone van Apple: y 660..1622

def x(i): return W / 2 + (i - NOW) * DX
def y(cm): return Y_TOP + (TOP_CM - cm) / (TOP_CM - BOT_CM) * (Y_BOT - Y_TOP)

def path(vals, start=0):
    pts = [(x(start + i), y(v)) for i, v in enumerate(vals)]
    # vloeiend met Catmull-Rom naar Bezier
    s = f"M{pts[0][0]:.1f},{pts[0][1]:.1f}"
    for k in range(len(pts) - 1):
        p0 = pts[max(k - 1, 0)]; p1 = pts[k]; p2 = pts[k + 1]; p3 = pts[min(k + 2, len(pts) - 1)]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        s += f" C{c1[0]:.1f},{c1[1]:.1f} {c2[0]:.1f},{c2[1]:.1f} {p2[0]:.1f},{p2[1]:.1f}"
    return s

meting = d["meting"][:NOW + 1]
verw = d["verwachting"][NOW:]
astro = d["astronomisch"]
mpath = path(meting)
fill = mpath + f" L{x(NOW):.1f},{H} L{x(0):.1f},{H} Z"
nx, ny = x(NOW), y(meting[-1])
grid = "".join(f'<line x1="0" x2="{W}" y1="{y(c):.1f}" y2="{y(c):.1f}" stroke="#9fb4c8" stroke-opacity="0.07" stroke-width="4"/>'
               for c in (150, 100, 50, 0, -50, -100))
# maan: 96% verlicht, afnemend (donker randje rechts)
mx, my, mr = W / 2 - 520, 560, 78

svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<defs>
  <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#050b13"/><stop offset="1" stop-color="#0b2336"/></linearGradient>
  <linearGradient id="fill" x1="0" y1="{Y_TOP}" x2="0" y2="{H}" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#38bdf8" stop-opacity="0.42"/><stop offset="0.55" stop-color="#38bdf8" stop-opacity="0.10"/><stop offset="1" stop-color="#38bdf8" stop-opacity="0"/></linearGradient>
  <radialGradient id="glow"><stop offset="0" stop-color="#38bdf8" stop-opacity="0.55"/><stop offset="1" stop-color="#38bdf8" stop-opacity="0"/></radialGradient>
  <radialGradient id="mglow"><stop offset="0.4" stop-color="#f3e6c8" stop-opacity="0.25"/><stop offset="1" stop-color="#f3e6c8" stop-opacity="0"/></radialGradient>
  <filter id="blur" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="18"/></filter>
</defs>
<rect width="{W}" height="{H}" fill="url(#bg)"/>
<rect x="{nx:.1f}" y="0" width="{W - nx:.1f}" height="{H}" fill="#ffffff" fill-opacity="0.025"/>
{grid}
<line x1="{nx:.1f}" x2="{nx:.1f}" y1="560" y2="{H}" stroke="#c8d6e2" stroke-opacity="0.35" stroke-width="5" stroke-dasharray="6 18"/>
<path d="{path(astro)}" fill="none" stroke="#a9b6c2" stroke-opacity="0.75" stroke-width="9" stroke-dasharray="26 22" stroke-linecap="round"/>
<path d="{fill}" fill="url(#fill)"/>
<path d="{path(verw, NOW)}" fill="none" stroke="#ff7a54" stroke-width="30" stroke-opacity="0.35" filter="url(#blur)"/>
<path d="{path(verw, NOW)}" fill="none" stroke="#ff7a54" stroke-width="17" stroke-linecap="round" stroke-linejoin="round"/>
<path d="{mpath}" fill="none" stroke="#38bdf8" stroke-width="30" stroke-opacity="0.35" filter="url(#blur)"/>
<path d="{mpath}" fill="none" stroke="#38bdf8" stroke-width="17" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="{nx:.1f}" cy="{ny:.1f}" r="150" fill="url(#glow)"/>
<circle cx="{nx:.1f}" cy="{ny:.1f}" r="40" fill="#0d2a3d" stroke="#38bdf8" stroke-opacity="0.6" stroke-width="10"/>
<circle cx="{nx:.1f}" cy="{ny:.1f}" r="24" fill="#ffffff"/>
<circle cx="{mx}" cy="{my}" r="{mr * 2.6:.0f}" fill="url(#mglow)"/>
<circle cx="{mx}" cy="{my}" r="{mr}" fill="#f1e4c6"/>
<path d="M{mx},{my - mr} A{mr},{mr} 0 0 1 {mx},{my + mr} A{mr * 0.84:.1f},{mr} 0 0 0 {mx},{my - mr} Z" fill="#0a1a28" fill-opacity="0.55"/>
</svg>'''
open(SVG, "w").write(svg)
print(SVG)

js = f"""const {{chromium}} = require('playwright');
(async () => {{ const b = await chromium.launch(); const p = await b.newPage({{viewport: {{width: {W}, height: {H}}}}});
await p.setContent('<html><body style="margin:0">' + require('fs').readFileSync({json.dumps(os.path.abspath(SVG))}, 'utf8') + '</body></html>');
await p.screenshot({{path: {json.dumps(os.path.abspath(OUT))}}}); await b.close(); }})();"""
try:
    subprocess.run(["node", "-e", js], check=True)
    print(OUT)
except Exception as e:
    print("PNG niet gemaakt (Playwright ontbreekt?); open de SVG en exporteer naar PNG:", e)
