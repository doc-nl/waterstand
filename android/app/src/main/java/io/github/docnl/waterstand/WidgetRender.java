package io.github.docnl.waterstand;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.text.TextUtils;

/** Tekent een widget als bitmap, zoals Views.swift van de iOS-widgets. Maten in dp. */
final class WidgetRender {
    private WidgetRender() {}

    /** Wat een widget laat zien op één moment. */
    static final class Entry {
        long now;
        /** Uren die de grafiek terug en vooruit kijkt. */
        int terug = WaterWidget.TERUG, vooruit = WaterWidget.VOORUIT;
        Stations.Station station;
        WaterData data;
        String melding;
        /** NAP boven ALAT als de hoogte t.o.v. ALAT aan staat, anders Alat.NONE. */
        int alat = Alat.NONE;
    }

    /** Afgeleide teksten en kleuren. */
    private static final class Info {
        String naam = L.t("Waterstand"), getal = Format.MINUS, trend = "", eenheid = "cm NAP";
        /** Opgeteld bij elke getoonde hoogte (NAP boven ALAT, of 0). */
        int verschuif;
        int getalKleur = Theme.MEAS, trendKleur = Theme.STN;
        /** Naam van de gehaalde grens van Rijkswaterstaat, of null. */
        String grens;
        WaterData.Tide hw = new WaterData.Tide(), lw = new WaterData.Tide();

        Info(Entry e) {
            if (e.station != null) {
                naam = e.station.naam;
                eenheid = e.station.eenheid();
            }
            if (e.alat != Alat.NONE) {
                verschuif = e.alat;
                eenheid = "cm ALAT";
            }
            WaterData d = e.data;
            if (d == null || !d.valid || d.lastSlot() < 0) return;
            int v = d.lastMeasurement;
            getal = Format.signed(v + verschuif);
            getalKleur = kleur(v, e.station != null ? e.station.code : null);
            grens = grens(getalKleur);
            int rate = d.ratePerHour();
            if (rate != WaterData.NO_VALUE) {
                trend = (rate > 0 ? "↑" : rate < 0 ? "↓" : "→") + " " + L.t("{0} cm/u", Math.abs(rate));
                trendKleur = rate > 0 ? Theme.UP : rate < 0 ? Theme.DOWN : Theme.STN;
            }
            WaterData.TideInfo ti = d.shownTides(e.now);
            if (ti.hw.valid) hw = new WaterData.Tide(ti.hw.time, ti.hw.value + verschuif);
            if (ti.lw.valid) lw = new WaterData.Tide(ti.lw.time, ti.lw.value + verschuif);
        }

        /** Naam van de gehaalde grens bij deze kleur, of null: de kleur alleen is niet genoeg. */
        private static String grens(int kleur) {
            if (kleur == Theme.LOW) return L.t("Verlaagde waterstand");
            for (int i = 0; i < 4; ++i) if (kleur == Theme.CLASS_COLORS[i]) return Theme.classNames()[i];
            return null;
        }

        /** Blauw zoals de meting; voorbij een grens van Rijkswaterstaat in de kleur van die grens. */
        static int kleur(int v, String code) {
            int[] g = code != null ? Grenzen.of(code) : null;
            if (g == null) return Theme.MEAS;
            for (int i = 3; i >= 0; --i) if (g[i + 1] != Grenzen.NONE && v >= g[i + 1]) return Theme.CLASS_COLORS[i];
            if (g[0] != Grenzen.NONE && v < g[0]) return Theme.LOW;
            return Theme.MEAS;
        }
    }

    /** Tekst voor TalkBack: meetpunt, waterstand, trend en het volgende hoog- en laagwater. */
    static String beschrijving(Entry e) {
        Info i = new Info(e);
        StringBuilder sb = new StringBuilder(i.naam);
        if (e.data == null || !e.data.valid || e.data.lastSlot() < 0) {
            sb.append(". ").append(e.melding != null ? e.melding : L.t("Geen actuele meting"));
            return sb.toString();
        }
        sb.append(". ").append(L.t("Waterstand {0} {1}", i.getal, i.eenheid));
        int rate = e.data.ratePerHour();
        if (rate != WaterData.NO_VALUE) {
            sb.append(", ").append(rate > 0 ? L.t("stijgt {0} cm per uur", rate)
                    : rate < 0 ? L.t("daalt {0} cm per uur", -rate) : L.t("gelijk"));
        }
        if (i.grens != null) sb.append(". ").append(i.grens);
        if (i.hw.valid) sb.append(". ").append(L.t("Hoogwater om {0}, {1} cm", Format.clock(i.hw.time), Format.signed(i.hw.value)));
        if (i.lw.valid) sb.append(". ").append(L.t("Laagwater om {0}, {1} cm", Format.clock(i.lw.time), Format.signed(i.lw.value)));
        return sb.toString();
    }

    private static float s;  // pixels per dp
    /** Hoogte van de regel met de eenheid. */
    private static final float EENHEID = 14;
    private static final Paint P = new Paint(Paint.ANTI_ALIAS_FLAG);

    static Bitmap render(int kind, Entry e, int wDp, int hDp, float scale) {
        s = scale;
        Bitmap bmp = Bitmap.createBitmap(Math.max(1, Math.round(wDp * s)), Math.max(1, Math.round(hDp * s)),
                Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(bmp);
        P.reset();
        P.setAntiAlias(true);
        P.setColor(Theme.BG);
        c.drawRoundRect(new RectF(0, 0, bmp.getWidth(), bmp.getHeight()), 16 * s, 16 * s, P);
        c.scale(s, s);
        float pad = 12;
        float w = wDp - 2 * pad, h = hDp - 2 * pad;
        c.translate(pad, pad);
        Info i = new Info(e);
        if (kind == WaterWidget.GETAL) getal(c, e, i, w, h);
        else if (kind == WaterWidget.GRAFIEK) kleineGrafiek(c, e, i, w, h);
        else breed(c, e, i, w, h);
        return bmp;
    }

    // ---- Tekst ---------------------------------------------------------------------------

    private static void font(float size, int color, String family, int style) {
        P.setShader(null);
        P.setPathEffect(null);
        P.setStyle(Paint.Style.FILL);
        P.setTextSize(size);
        P.setColor(color);
        P.setTypeface(Typeface.create(family, style));
        P.setTextAlign(Paint.Align.LEFT);
    }

    /** Tekst met de bovenkant op y; afgekapt op maxW. Geeft de onderkant. */
    private static float text(Canvas c, String t, float x, float y, float maxW, Paint.Align align) {
        Paint.FontMetrics fm = P.getFontMetrics();
        String fit = TextUtils.ellipsize(t, new android.text.TextPaint(P), maxW, TextUtils.TruncateAt.END).toString();
        P.setTextAlign(align);
        c.drawText(fit, x, y - fm.ascent, P);
        P.setTextAlign(Paint.Align.LEFT);
        return y - fm.ascent + fm.descent;
    }

    /** Groot getal, kleiner gemaakt tot het past, met een driehoekje ervoor als een grens gehaald is. */
    private static float bigNumber(Canvas c, Info i, float size, float x, float y, float maxW, Paint.Align a) {
        font(size, i.getalKleur, "sans-serif-black", Typeface.NORMAL);
        float extra = i.grens != null ? DRIEHOEK + 4 : 0;
        while (P.measureText(i.getal) > maxW - extra && size > 14) {
            size -= 2;
            P.setTextSize(size);
        }
        if (i.grens == null) return text(c, i.getal, x, y, maxW, a);
        float links = a == Paint.Align.CENTER ? x - (P.measureText(i.getal) + extra) / 2 : x;
        driehoek(c, links, y - P.getFontMetrics().ascent, i.getalKleur);
        P.setColor(i.getalKleur);
        return text(c, i.getal, links + extra, y, maxW - extra, Paint.Align.LEFT);
    }

    private static void melding(Canvas c, Entry e, float x, float y, float w, float h) {
        font(12, Theme.DIM, "sans-serif", Typeface.NORMAL);
        String m = e.melding != null ? e.melding : L.t("Ophalen…");
        android.text.StaticLayout l = new android.text.StaticLayout(m, new android.text.TextPaint(P), (int) w,
                android.text.Layout.Alignment.ALIGN_CENTER, 1f, 0f, false);
        c.save();
        c.translate(x, y + Math.max(0, (h - l.getHeight()) / 2));
        l.draw(c);
        c.restore();
    }

    /** "HW 01:05 +92" */
    private static float getijRegel(Canvas c, String wat, WaterData.Tide t, float x, float y) {
        font(12.5f, Theme.DIM, "sans-serif", Typeface.NORMAL);
        Paint.FontMetrics fm = P.getFontMetrics();
        float base = y - fm.ascent;
        c.drawText(wat + " ", x, base, P);
        x += P.measureText(wat + " ");
        font(12.5f, Theme.TEXT, "sans-serif-medium", Typeface.NORMAL);
        String tijd = Format.clock(t.time) + " ";
        c.drawText(tijd, x, base, P);
        x += P.measureText(tijd);
        font(12.5f, Theme.LEG, "sans-serif", Typeface.NORMAL);
        c.drawText(Format.signed(t.value), x, base, P);
        return base + fm.descent + 2;
    }

    private static float naam(Canvas c, String naam, float x, float y, float w) {
        font(12, Theme.STN, "sans-serif-medium", Typeface.NORMAL);
        return text(c, naam, x, y, w, Paint.Align.LEFT);
    }

    /** "cm NAP": onder HW en LW, of onder het grote getal als het meetpunt geen hoog- en laagwater heeft. */
    private static float eenheid(Canvas c, Info i, float x, float y, float maxW, Paint.Align align) {
        font(12, Theme.DIM, "sans-serif", Typeface.NORMAL);
        return text(c, i.eenheid, x, y, maxW, align);
    }

    private static final float DRIEHOEK = 11;

    /** Waarschuwingsdriehoek van 11 breed met de onderkant op de basislijn. */
    private static void driehoek(Canvas c, float x, float base, int kleur) {
        Path p = new Path();
        p.moveTo(x + 5.5f, base - 10);
        p.lineTo(x + 11, base);
        p.lineTo(x, base);
        p.close();
        P.setStyle(Paint.Style.FILL);
        P.setColor(kleur);
        c.drawPath(p, P);
        P.setColor(Theme.BG);
        c.drawRect(x + 4.8f, base - 7, x + 6.2f, base - 3.4f, P);
        c.drawRect(x + 4.8f, base - 2.5f, x + 6.2f, base - 1.1f, P);
    }

    // ---- Klein: waterstand -----------------------------------------------------------------

    private static void getal(Canvas c, Entry e, Info i, float w, float h) {
        font(12, Theme.STN, "sans-serif-medium", Typeface.NORMAL);
        float y = text(c, i.naam, w / 2, 0, w, Paint.Align.CENTER);
        if (e.data == null) {
            melding(c, e, 0, y, w, h - y);
            return;
        }
        int regels = (i.hw.valid ? 1 : 0) + (i.lw.valid ? 1 : 0);
        boolean getij = regels > 0;  // dan staat de eenheid onder HW en LW
        float onder = getij ? h - regels * 17 - EENHEID : h;
        float mid = (y + onder) / 2;
        float size = Math.min(54, (onder - y) * (getij ? 0.95f : 0.62f));
        font(size, i.getalKleur, "sans-serif-black", Typeface.NORMAL);
        Paint.FontMetrics fm = P.getFontMetrics();
        float numH = fm.descent - fm.ascent;
        float top = mid - (getij ? numH : numH + EENHEID) / 2;
        float yy = bigNumber(c, i, size, w / 2, top, w, Paint.Align.CENTER);
        eenheid(c, i, w / 2, getij ? h - EENHEID : yy - 4, w, Paint.Align.CENTER);
        float ry = onder;
        float lineW = 0;
        font(12.5f, Theme.TEXT, "sans-serif-medium", Typeface.NORMAL);
        lineW = P.measureText("HW 00:00 +000");
        float rx = Math.max(0, (w - lineW) / 2);
        if (i.hw.valid) ry = getijRegel(c, L.t("HW"), i.hw, rx, ry);
        if (i.lw.valid) getijRegel(c, L.t("LW"), i.lw, rx, ry);
    }

    // ---- Klein: grafiek ---------------------------------------------------------------------

    private static void kleineGrafiek(Canvas c, Entry e, Info i, float w, float h) {
        font(15, i.getalKleur, "sans-serif-black", Typeface.NORMAL);
        float gw = e.data != null ? P.measureText(i.getal) : 0;
        if (e.data != null) {
            text(c, i.getal, w, -2, w, Paint.Align.RIGHT);
            if (i.grens != null) {
                driehoek(c, w - gw - 15, -2 - P.getFontMetrics().ascent - 1, i.getalKleur);
                gw += 15;
            }
        }
        float y = naam(c, i.naam, 0, 0, w - gw - 6) + 4;
        if (e.data == null) {
            melding(c, e, 0, y, w, h - y);
            return;
        }
        grafiek(c, e.data, e.now, e.terug, e.vooruit, false, i, 0, y, w, h - y);
    }

    // ---- Breed ---------------------------------------------------------------------------------

    private static void breed(Canvas c, Entry e, Info i, float w, float h) {
        float lw = 112;
        float y = naam(c, i.naam, 0, 0, lw);
        if (e.data == null) {
            melding(c, e, lw + 12, 0, w - lw - 12, h);
            return;
        }
        int regels = (i.hw.valid ? 1 : 0) + (i.lw.valid ? 1 : 0);
        boolean getij = regels > 0;  // dan staat de eenheid onder HW en LW
        float ry = h - EENHEID - regels * 17;
        // Lage widget: kleiner getal en geen trend, anders loopt het door HW en LW heen
        float ruimte = ry - y;
        boolean krap = getij && ruimte < 70;
        float size = krap ? Math.min(44, ruimte * 0.95f) : 44;
        y = bigNumber(c, i, size, 0, krap ? y + (ruimte - size * 1.17f) / 2 : y + 6, lw, Paint.Align.LEFT) - 4;
        float onder = eenheid(c, i, 0, getij ? h - EENHEID : y, lw, Paint.Align.LEFT);
        if (!getij) y = onder;
        if (!krap && !i.trend.isEmpty()) {
            font(13, i.trendKleur, "sans-serif-medium", Typeface.NORMAL);
            text(c, i.trend, 0, y + 2, lw, Paint.Align.LEFT);
        }
        if (i.hw.valid) ry = getijRegel(c, L.t("HW"), i.hw, 0, ry);
        if (i.lw.valid) getijRegel(c, L.t("LW"), i.lw, 0, ry);
        grafiek(c, e.data, e.now, e.terug, e.vooruit, true, i, lw + 12, 0, w - lw - 12, h);
    }

    // ---- Grafiek ----------------------------------------------------------------------------------

    /** Stap van de rasterlijnen: 2 tot 4 lijnen over het bereik. */
    static int stap(int bereik) {
        for (int st : new int[] {10, 25, 50, 100, 200, 500}) if (bereik <= st * 3) return st;
        return 1000;
    }

    private static void grafiek(Canvas c, WaterData d, long now, int terug, int vooruit, boolean breed,
                                Info gt, float ox, float oy, float width, float height) {
        c.save();
        c.translate(ox, oy);
        final long van = now - terug * 3600L, tot = now + vooruit * 3600L;
        int slot0 = (int) Math.max(0, (van - d.gridStart) / WaterData.SLOT_SECONDS);
        int slot1 = (int) Math.min(WaterData.GRID_SLOTS - 1, (tot - d.gridStart + WaterData.SLOT_SECONDS - 1) / WaterData.SLOT_SECONDS);
        if (slot1 <= slot0) {
            c.restore();
            return;
        }
        int laatste = d.lastSlot();
        int lo = Integer.MAX_VALUE, hi = Integer.MIN_VALUE;
        for (int sr = 0; sr < WaterData.SERIES_COUNT; ++sr) {
            for (int k = slot0; k <= slot1; ++k) {
                int v = d.valueAt(sr, k);
                if (v == WaterData.NO_VALUE) continue;
                lo = Math.min(lo, v);
                hi = Math.max(hi, v);
            }
        }
        if (lo > hi) {
            c.restore();
            return;
        }
        // Schaal in getoonde waarden (cm ALAT of NAP), zodat het ronde getallen zijn
        lo += gt.verschuif;
        hi += gt.verschuif;
        int stap = stap(hi - lo);
        final double yLo = Math.floor((double) lo / stap) * stap, yHi = Math.ceil((double) hi / stap) * stap;
        final double yLoNap = yLo - gt.verschuif;  // voor de lijnen, die in cm NAP blijven
        final double span = Math.max(yHi - yLo, stap);
        int maxTekens = Math.max(Format.signed((int) yLo).length(), Format.signed((int) yHi).length());
        final float links = maxTekens * 5.6f + 5, rechts = width - 1;
        final float boven = breed ? 6 : 13, onder = height - (breed ? 14 : 12);

        // Rasterlijnen en schaal
        Paint ln = new Paint(Paint.ANTI_ALIAS_FLAG);
        ln.setStyle(Paint.Style.STROKE);
        ln.setStrokeWidth(1);
        font(9, Theme.DIM, "sans-serif-medium", Typeface.NORMAL);
        P.setTextAlign(Paint.Align.RIGHT);
        Paint.FontMetrics fm = P.getFontMetrics();
        for (double v = yLo; v <= yHi + 0.5; v += stap) {
            float yy = y(v, yLo, span, boven, onder);
            ln.setColor(v == 0 ? Theme.ZERO : Theme.GRID);
            c.drawLine(links, yy, rechts, yy, ln);
            c.drawText(Format.signed((int) v), links - 4, yy - (fm.ascent + fm.descent) / 2, P);
        }
        P.setTextAlign(Paint.Align.LEFT);

        ln.setStrokeCap(Paint.Cap.ROUND);
        ln.setStrokeJoin(Paint.Join.ROUND);
        ln.setColor(Theme.ASTRO);
        ln.setStrokeWidth(1.4f);
        ln.setPathEffect(new DashPathEffect(new float[] {4, 4}, 0));
        c.drawPath(lijn(d, WaterData.ASTRONOMISCH, slot0, slot1, van, tot, links, rechts, yLoNap, span, boven, onder), ln);
        ln.setPathEffect(null);
        ln.setColor(Theme.FCST);
        ln.setStrokeWidth(1.5f);
        c.drawPath(lijn(d, WaterData.VERWACHTING, laatste >= 0 ? Math.max(slot0, laatste) : slot0, slot1, van, tot,
                links, rechts, yLoNap, span, boven, onder), ln);
        if (laatste >= 0) {
            ln.setColor(Theme.MEAS);
            ln.setStrokeWidth(3);
            c.drawPath(lijn(d, WaterData.METING, slot0, Math.min(slot1, laatste), van, tot, links, rechts, yLoNap, span,
                    boven, onder), ln);
        }
        // Lijn bij nu
        ln.setColor((Theme.LEG & 0x00FFFFFF) | 0xB3000000);
        ln.setStrokeWidth(1);
        ln.setStrokeCap(Paint.Cap.BUTT);
        ln.setPathEffect(new DashPathEffect(new float[] {2, 3}, 0));
        float nx = x(now, van, tot, links, rechts);
        c.drawLine(nx, boven, nx, onder, ln);

        Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);
        if (laatste >= 0 && d.lastMeasurementTime >= van) {
            float cx = x(d.lastMeasurementTime, van, tot, links, rechts);
            float cy = y(d.lastMeasurement, yLoNap, span, boven, onder);
            dot.setColor(Theme.BG);
            c.drawCircle(cx, cy, 5, dot);
            dot.setColor(Theme.MEAS);
            c.drawCircle(cx, cy, 3.5f, dot);
        }
        // Volgend hoog- en laagwater
        WaterData.Tide[] ts = {gt.hw, gt.lw};
        String[] wat = {L.t("HW"), L.t("LW")};
        for (int k = 0; k < 2; ++k) {
            WaterData.Tide t = ts[k];
            if (!t.valid || t.time > tot) continue;
            float cx = x(t.time, van, tot, links, rechts), cy = y(t.value, yLo, span, boven, onder);
            dot.setColor(Theme.FCST);
            c.drawCircle(cx, cy, 2.5f, dot);
            if (breed) font(9, Theme.LEG, "sans-serif", Typeface.NORMAL);
            else font(10, Theme.TEXT, "sans-serif-medium", Typeface.NORMAL);
            String label = breed ? wat[k] : Format.signed(t.value);
            float lx = Math.min(Math.max(cx, links + 10), rechts - 10);
            Paint.FontMetrics f2 = P.getFontMetrics();
            P.setTextAlign(Paint.Align.CENTER);
            c.drawText(label, lx, k == 0 ? cy - 4 - f2.descent : cy + 4 - f2.ascent, P);
            P.setTextAlign(Paint.Align.LEFT);
        }
        if (breed) {
            font(9, Theme.DIM, "sans-serif", Typeface.NORMAL);
            float ty = height - 1 - P.getFontMetrics().descent;
            String nu = L.t("nu"), begin = Format.MINUS + L.t("{0} u", terug);
            // Kijkt de grafiek vooral vooruit, dan staat "nu" dicht bij de linkerrand: dan alleen "nu"
            if (links + P.measureText(begin) + 3 <= nx - P.measureText(nu) / 2) c.drawText(begin, links, ty, P);
            P.setTextAlign(Paint.Align.CENTER);
            c.drawText(nu, nx, ty, P);
            P.setTextAlign(Paint.Align.RIGHT);
            c.drawText("+" + L.t("{0} u", vooruit), rechts, ty, P);
            P.setTextAlign(Paint.Align.LEFT);
        }
        c.restore();
    }

    private static float x(long t, long van, long tot, float links, float rechts) {
        return links + (float) ((double) (t - van) / (tot - van)) * (rechts - links);
    }

    private static float y(double v, double yLo, double span, float boven, float onder) {
        return onder - (float) ((v - yLo) / span) * (onder - boven);
    }

    private static Path lijn(WaterData d, int sr, int a, int b, long van, long tot, float links, float rechts,
                             double yLo, double span, float boven, float onder) {
        Path p = new Path();
        boolean open = false;
        for (int k = a; k <= b; ++k) {
            int v = d.valueAt(sr, k);
            if (v == WaterData.NO_VALUE) {
                open = false;
                continue;
            }
            float px = x(d.timeOf(k), van, tot, links, rechts), py = y(v, yLo, span, boven, onder);
            if (open) p.lineTo(px, py);
            else p.moveTo(px, py);
            open = true;
        }
        return p;
    }
}
