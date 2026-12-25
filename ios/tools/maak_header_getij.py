#!/usr/bin/env python3
"""Header voor de productpagina: het echte getij van Hoek van Holland, do 26 november 2026 (springtij),
24 uur terug en 24 uur vooruit, met de maan boven "nu". Zonder tekst, dus geschikt voor elke taal.

Alles wat ertoe doet staat in het veilige vlak van Apple (het "nu"-punt, de maan en de twee hoogwaters
eromheen); links en rechts loopt het getij gewoon door.

Gebruik (vanuit ios/): python3 tools/maak_header_getij.py [map]
Maakt in appstore/ (of de map) header.svg/.png (universeel, 5244 x 2950) en header-21x9.svg/.png
(productpagina, 3840 x 1646). De PNG's vragen Playwright (Node).
"""
import json, os, subprocess, sys

d = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "header_getij_hvh_2026-11-26.json")))
NOW = 144                       # index van 9:40
TOP_CM, BOT_CM = 160, -110

# breedte, hoogte, bovenkant en onderkant van de grafiek, midden en straal van de maan, schaal van de lijnen
# Veilig vlak: universeel x 1921..3323, y 660..1622; 21:9 x 1097..2743, y 493..1154
FORMATEN = {
    "header": (5244, 2950, 720, 1660, 850, 130, 1.0),
    "header-21x9": (3840, 1646, 530, 1150, 612, 88, 0.72),
}


def pad(pts):
    """Vloeiende lijn: Catmull-Rom naar Bezier."""
    s = f"M{pts[0][0]:.1f},{pts[0][1]:.1f}"
    for k in range(len(pts) - 1):
        p0 = pts[max(k - 1, 0)]; p1 = pts[k]; p2 = pts[k + 1]; p3 = pts[min(k + 2, len(pts) - 1)]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        s += f" C{c1[0]:.1f},{c1[1]:.1f} {c2[0]:.1f},{c2[1]:.1f} {p2[0]:.1f},{p2[1]:.1f}"
    return s


def teken(W, H, y_top, y_bot, my, mr, k):
    """De afbeelding als SVG; mr = 0 laat de maan weg."""
    dx = W / 288                # 48 uur over de hele breedte

    def x(i): return W / 2 + (i - NOW) * dx
    def y(cm): return y_top + (TOP_CM - cm) / (TOP_CM - BOT_CM) * (y_bot - y_top)
    def path(vals, start=0): return pad([(x(start + i), y(v)) for i, v in enumerate(vals)])

    meting = d["meting"][:NOW + 1]
    verw = path(d["verwachting"][NOW:], NOW)
    mpath = path(meting)
    fill = mpath + f" L{x(NOW):.1f},{H} L{x(0):.1f},{H} Z"
    nx, ny = x(NOW), y(meting[-1])
    grid = "".join(f'<line x1="0" x2="{W}" y1="{y(c):.1f}" y2="{y(c):.1f}" stroke="#9fb4c8" stroke-opacity="0.07" stroke-width="{4 * k:.1f}"/>'
                   for c in (150, 100, 50, 0, -50, -100))
    # maan: 96% verlicht, afnemend (donker randje rechts)
    mx = W / 2
    maan = f'''<circle cx="{mx}" cy="{my}" r="{mr * 2.6:.0f}" fill="url(#mglow)"/>
<circle cx="{mx}" cy="{my}" r="{mr}" fill="#f1e4c6"/>
<path d="M{mx},{my - mr} A{mr},{mr} 0 0 1 {mx},{my + mr} A{mr * 0.84:.1f},{mr} 0 0 0 {mx},{my - mr} Z" fill="#0a1a28" fill-opacity="0.55"/>''' if mr else ""
    lijn = f'''<line x1="{nx:.1f}" x2="{nx:.1f}" y1="{my + mr * 1.6 if mr else y_top:.0f}" y2="{H}" stroke="#c8d6e2" stroke-opacity="0.35" stroke-width="{5 * k:.1f}" stroke-dasharray="{6 * k:.1f} {18 * k:.1f}"/>'''
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<defs>
  <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#050b13"/><stop offset="1" stop-color="#0b2336"/></linearGradient>
  <linearGradient id="fill" x1="0" y1="{y_top}" x2="0" y2="{H}" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#38bdf8" stop-opacity="0.42"/><stop offset="0.55" stop-color="#38bdf8" stop-opacity="0.10"/><stop offset="1" stop-color="#38bdf8" stop-opacity="0"/></linearGradient>
  <radialGradient id="glow"><stop offset="0" stop-color="#38bdf8" stop-opacity="0.55"/><stop offset="1" stop-color="#38bdf8" stop-opacity="0"/></radialGradient>
  <radialGradient id="mglow"><stop offset="0.4" stop-color="#f3e6c8" stop-opacity="0.25"/><stop offset="1" stop-color="#f3e6c8" stop-opacity="0"/></radialGradient>
  <filter id="blur" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="{18 * k:.1f}"/></filter>
</defs>
<rect width="{W}" height="{H}" fill="url(#bg)"/>
<rect x="{nx:.1f}" y="0" width="{W - nx:.1f}" height="{H}" fill="#ffffff" fill-opacity="0.025"/>
{grid}
{lijn}
<path d="{path(d["astronomisch"])}" fill="none" stroke="#a9b6c2" stroke-opacity="0.75" stroke-width="{9 * k:.1f}" stroke-dasharray="{26 * k:.1f} {22 * k:.1f}" stroke-linecap="round"/>
<path d="{fill}" fill="url(#fill)"/>
<path d="{verw}" fill="none" stroke="#ff7a54" stroke-width="{30 * k:.1f}" stroke-opacity="0.35" filter="url(#blur)"/>
<path d="{verw}" fill="none" stroke="#ff7a54" stroke-width="{17 * k:.1f}" stroke-linecap="round" stroke-linejoin="round"/>
<path d="{mpath}" fill="none" stroke="#38bdf8" stroke-width="{30 * k:.1f}" stroke-opacity="0.35" filter="url(#blur)"/>
<path d="{mpath}" fill="none" stroke="#38bdf8" stroke-width="{17 * k:.1f}" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="{nx:.1f}" cy="{ny:.1f}" r="{150 * k:.0f}" fill="url(#glow)"/>
<circle cx="{nx:.1f}" cy="{ny:.1f}" r="{40 * k:.0f}" fill="#0d2a3d" stroke="#38bdf8" stroke-opacity="0.6" stroke-width="{10 * k:.1f}"/>
<circle cx="{nx:.1f}" cy="{ny:.1f}" r="{24 * k:.0f}" fill="#ffffff"/>
{maan}
</svg>'''


def naar_png(html, W, H, uit):
    """Tekent een stuk HTML met Playwright (Node) naar een PNG zonder alfakanaal."""
    js = f"""const {{chromium}} = require('playwright');
(async () => {{ const b = await chromium.launch(); const p = await b.newPage({{viewport: {{width: {W}, height: {H}}}}});
await p.setContent(require('fs').readFileSync(0, 'utf8')); await p.evaluate(() => document.fonts.ready);
await p.screenshot({{path: {json.dumps(os.path.abspath(uit))}}}); await b.close(); }})();"""
    subprocess.run(["node", "-e", js], input=html, text=True, check=True)
    print(uit)


if __name__ == "__main__":
    doel = sys.argv[1] if len(sys.argv) > 1 else "appstore"
    for naam, maten in FORMATEN.items():
        svg = teken(*maten)
        open(os.path.join(doel, naam + ".svg"), "w").write(svg)
        try:
            naar_png(f'<body style="margin:0">{svg}</body>', maten[0], maten[1], os.path.join(doel, naam + ".png"))
        except Exception as e:
            print("PNG niet gemaakt (Playwright ontbreekt?); open de SVG en exporteer naar PNG:", e)
