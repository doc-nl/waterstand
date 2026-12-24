package io.github.docnl.waterstand;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Calendar;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Astronomische getijkalender: hoog- en laagwater per dag voor een zelf te kiezen datum, met
 * getijverschil, springtij en doodtij. Bron: het astronomisch getij van Rijkswaterstaat (alleen zon
 * en maan). Rijkswaterstaat levert daarvan ook kant-en-klare hoog- en laagwatertijden op de minuut
 * ("Getijextreem berekend", groepering GETETBRKD2; op zee in MSL: GETETBRKDMSL2), zo'n 40 kB per
 * maand; beschikbaar tot en met 31 december 2027 en jaren terug. Waar die extremen ontbreken,
 * worden ze uit het astronomisch getij per 10 minuten gehaald. Zelfde logica als GetijKalender.swift.
 */
final class GetijKalender {
    private GetijKalender() {}

    /** Hoog- of laagwater: tijd (epoch-seconden), hoogte in cm. */
    static final class Extreme {
        final long t;
        final int cm;
        final boolean high;

        Extreme(long t, int cm, boolean high) {
            this.t = t;
            this.cm = cm;
            this.high = high;
        }
    }

    static final class Day {
        /** Lokale middernacht. */
        final long start, end;
        final List<Extreme> extremes;
        /** Getijverschil (hoogwater min laagwater, zie dayRange), of NONE. */
        final int range;
        final boolean spring, neap;
        /** Maanfase die op deze dag valt (0 nieuw, 0,25 eerste kwartier, 0,5 vol, 0,75 laatste), of NaN. */
        final double quarter;

        Day(long start, long end, List<Extreme> extremes, int range, boolean spring, boolean neap, double quarter) {
            this.start = start;
            this.end = end;
            this.extremes = extremes;
            this.range = range;
            this.spring = spring;
            this.neap = neap;
            this.quarter = quarter;
        }
    }

    static final class Month {
        final int year, month;  // month 1..12
        final List<Day> days;
        /** Gemiddeld getijverschil over de maand (en de dagen eromheen). */
        final int mean;

        Month(int year, int month, List<Day> days, int mean) {
            this.year = year;
            this.month = month;
            this.days = days;
            this.mean = mean;
        }

        /** Te weinig getij om over springtij en doodtij te praten (bovenrivieren, meren). */
        boolean tidal() {
            return mean >= 10;
        }

        Day day(long start) {
            for (Day d : days) if (d.start == start) return d;
            return null;
        }
    }

    static final int NONE = Integer.MIN_VALUE;
    /** Dagen extra aan weerszijden: springtij en doodtij vergelijken een dag met vier dagen ervoor en erna. */
    static final int MARGIN_DAYS = 6;
    static final int SLOT = 600;

    /** Map voor bewaarde maanden; zet de app (getCacheDir()/getijkalender). */
    static File dir;

    private static final Map<String, List<Extreme>> MEMORY = new HashMap<>();
    private static final Map<String, int[]> CURVES = new HashMap<>();

    /** Begin (lokale middernacht) van een dag, k dagen na de eerste van de maand. */
    static long dayStart(int year, int month, int k) {
        Calendar c = Calendar.getInstance();
        c.clear();
        c.set(year, month - 1, 1, 0, 0, 0);
        c.add(Calendar.DAY_OF_MONTH, k);
        return c.getTimeInMillis() / 1000L;
    }

    static int daysInMonth(int year, int month) {
        Calendar c = Calendar.getInstance();
        c.clear();
        c.set(year, month - 1, 1);
        return c.getActualMaximum(Calendar.DAY_OF_MONTH);
    }

    /**
     * De maand voor dit meetpunt, of null als Rijkswaterstaat er (nog) geen astronomisch getij van
     * heeft. Blokkeert: niet op de hoofdthread aanroepen.
     */
    static Month month(String code, boolean msl, int year, int month) throws IOException {
        int n = daysInMonth(year, month);
        long[] starts = new long[n + 2 * MARGIN_DAYS + 1];
        for (int k = 0; k < starts.length; k++) starts[k] = dayStart(year, month, k - MARGIN_DAYS);
        long from = starts[0], to = starts[starts.length - 1];
        String key = String.format(Locale.ROOT, "%s_%04d-%02d", code, year, month);
        List<Extreme> ex;
        synchronized (MEMORY) {
            ex = MEMORY.get(key);
        }
        if (ex == null) ex = load(key);
        if (ex == null) {
            ex = fetchExtremes(code, msl, from, to);
            // Alleen bewaren als de maand helemaal gedekt is: loopt het getij van Rijkswaterstaat
            // nog niet tot het eind, dan later opnieuw ophalen
            if (ex != null && !ex.isEmpty() && ex.get(ex.size() - 1).t >= starts[MARGIN_DAYS + n]) save(ex, key);
        }
        if (ex == null || ex.isEmpty()) return null;
        // Alleen getij in de dagen ervoor of erna (zoals januari als het getij tot eind december
        // gaat): deze maand zelf heeft geen getij
        boolean inMonth = false;
        for (Extreme e : ex) {
            if (e.t >= starts[MARGIN_DAYS] && e.t < starts[MARGIN_DAYS + n]) {
                inMonth = true;
                break;
            }
        }
        if (!inMonth) return null;
        synchronized (MEMORY) {
            MEMORY.put(key, ex);
        }
        return build(year, month, ex, starts);
    }

    /** Astronomisch getij per 10 minuten van een dag (voor de lijn op het dagscherm), of null. */
    static int[] curve(String code, long from, long to) throws IOException {
        String key = code + "|" + from;
        synchronized (CURVES) {
            if (CURVES.containsKey(key)) return CURVES.get(key);
        }
        String payload;
        try {
            payload = Rws.post(Rws.requestBody(code, WaterData.ASTRONOMISCH, from, to), "astronomisch");
        } catch (JSONException e) {
            throw new Rws.RwsException("astronomisch: " + L.t("aanvraag mislukt"));
        }
        if (payload == null) return null;
        int[] values;
        try {
            values = GetijMaand.parse(payload, from, (int) ((to - from) / SLOT) + 1);
        } catch (JSONException e) {
            throw new Rws.RwsException("astronomisch: " + L.t("onleesbaar antwoord"));
        }
        boolean any = false;
        for (int v : values) if (v != WaterData.NO_VALUE) any = true;
        if (!any) return null;
        synchronized (CURVES) {
            if (CURVES.size() > 60) CURVES.clear();
            CURVES.put(key, values);
        }
        return values;
    }

    private static List<Extreme> fetchExtremes(String code, boolean msl, long from, long to) throws IOException {
        try {
            String payload = Rws.post(extremesBody(code, msl, from, to), "hoog- en laagwater");
            if (payload != null) {
                List<long[]> pts = points(payload);
                if (pts.size() >= 4) return label(pts);
            }
            // Geen berekende extremen: zelf zoeken in het astronomisch getij per 10 minuten (ruim 1,5 MB)
            payload = Rws.post(Rws.requestBody(code, WaterData.ASTRONOMISCH, from, to), "astronomisch");
            if (payload == null) return null;
            return detect(GetijMaand.parse(payload, from, (int) ((to - from) / SLOT) + 1), from);
        } catch (JSONException e) {
            throw new Rws.RwsException("hoog- en laagwater: " + L.t("onleesbaar antwoord"));
        }
    }

    static String extremesBody(String code, boolean msl, long from, long to) throws JSONException {
        JSONObject aquo = new JSONObject()
                .put("Compartiment", new JSONObject().put("Code", "OW"))
                .put("Grootheid", new JSONObject().put("Code", "WATHTE"))
                .put("Hoedanigheid", new JSONObject().put("Code", msl ? "MSL" : "NAP"))
                .put("ProcesType", "astronomisch")
                .put("Groepering", new JSONObject().put("Code", msl ? "GETETBRKDMSL2" : "GETETBRKD2"));
        return new JSONObject()
                .put("Locatie", new JSONObject().put("Code", code))
                .put("AquoPlusWaarnemingMetadata", new JSONObject().put("AquoMetadata", aquo))
                .put("Periode", new JSONObject()
                        .put("Begindatumtijd", WaterData.formatIsoTime(from))
                        .put("Einddatumtijd", WaterData.formatIsoTime(to)))
                .toString();
    }

    /** Tijd en hoogte ({t, cm}) uit een antwoord van Rijkswaterstaat, op volgorde. */
    static List<long[]> points(String payload) throws JSONException {
        List<long[]> out = new ArrayList<>();
        JSONArray lijst = new JSONObject(payload).optJSONArray("WaarnemingenLijst");
        if (lijst == null) return out;
        for (int w = 0; w < lijst.length(); ++w) {
            JSONArray metingen = lijst.getJSONObject(w).optJSONArray("MetingenLijst");
            if (metingen == null) continue;
            for (int i = 0; i < metingen.length(); ++i) {
                JSONObject m = metingen.getJSONObject(i);
                JSONObject mw = m.optJSONObject("Meetwaarde");
                if (mw == null || !mw.has("Waarde_Numeriek") || mw.isNull("Waarde_Numeriek")) continue;
                long t = WaterData.parseIsoTime(m.optString("Tijdstip", ""));
                if (t == Long.MIN_VALUE) continue;
                double v = mw.getDouble("Waarde_Numeriek");
                if (Math.abs(v) < 100000) out.add(new long[] {t, Math.round(v)});
            }
        }
        Collections.sort(out, new Comparator<long[]>() {
            @Override
            public int compare(long[] a, long[] b) {
                return Long.compare(a[0], b[0]);
            }
        });
        return out;
    }

    /** Rijkswaterstaat zegt niet welke hoog en welke laag is: hoger dan de buren is hoogwater. */
    static List<Extreme> label(List<long[]> p) {
        List<Extreme> out = new ArrayList<>();
        for (int i = 0; i < p.size(); i++) {
            long sum = 0;
            int n = 0;
            if (i > 0) {
                sum += p.get(i - 1)[1];
                n++;
            }
            if (i + 1 < p.size()) {
                sum += p.get(i + 1)[1];
                n++;
            }
            int cm = (int) p.get(i)[1];
            long avg = n == 0 ? cm : sum / n;
            out.add(new Extreme(p.get(i)[0], cm, cm > avg));
        }
        return out;
    }

    /**
     * Hoog- en laagwater in een reeks per 10 minuten: hoogste (laagste) punt binnen 3 uur ervoor en
     * erna; bij een vlakke top telt het eerste punt.
     */
    static List<Extreme> detect(int[] v, long t0) {
        final int w = 18;
        List<Extreme> out = new ArrayList<>();
        if (v.length <= 2 * w) return out;
        for (int i = w; i < v.length - w; i++) {
            int x = v[i];
            if (x == WaterData.NO_VALUE) continue;
            boolean isHigh = true, isLow = true;
            for (int k = i - w; k <= i + w; k++) {
                if (k == i) continue;
                int o = v[k];
                if (o == WaterData.NO_VALUE) {
                    isHigh = false;
                    isLow = false;
                    break;
                }
                if (k < i ? o >= x : o > x) isHigh = false;
                if (k < i ? o <= x : o < x) isLow = false;
                if (!isHigh && !isLow) break;
            }
            if (isHigh || isLow) out.add(new Extreme(t0 + (long) i * SLOT, x, isHigh));
        }
        return out;
    }

    static Month build(int year, int month, List<Extreme> extremes, long[] dayStarts) {
        int n = dayStarts.length - 1;
        List<List<Extreme>> perDay = new ArrayList<>();
        for (int i = 0; i < n; i++) perDay.add(new ArrayList<Extreme>());
        int[] ranges = new int[n];
        Arrays.fill(ranges, NONE);
        int d = 0;
        for (Extreme e : extremes) {
            while (d < n && e.t >= dayStarts[d + 1]) d++;
            if (d >= n) break;
            if (e.t >= dayStarts[d]) perDay.get(d).add(e);
        }
        long total = 0;
        int known = 0;
        double[] exact = new double[n];
        for (int i = 0; i < n; i++) {
            exact[i] = dayRangeExact(extremes, dayStarts[i], dayStarts[i + 1]);
            if (Double.isNaN(exact[i])) continue;
            ranges[i] = (int) Math.round(exact[i]);
            total += ranges[i];
            known++;
        }
        int mean = known == 0 ? 0 : (int) Math.round((double) total / known);
        boolean tidal = mean >= 10;
        double[] quarters = new double[n];
        for (int i = 0; i < n; i++) quarters[i] = quarter(dayStarts[i], dayStarts[i + 1]);
        boolean[] springs = new boolean[n], neaps = new boolean[n];
        springNeap(exact, quarters, springs, neaps);
        List<Day> days = new ArrayList<>();
        for (int i = MARGIN_DAYS; i < n - MARGIN_DAYS; i++) {
            days.add(new Day(dayStarts[i], dayStarts[i + 1], perDay.get(i), ranges[i],
                    tidal && springs[i], tidal && neaps[i], quarters[i]));
        }
        return new Month(year, month, days, mean);
    }

    /** Halve getijperiode (6 u 10 min) voor en na elk uur waarover het getijverschil wordt bepaald. */
    static final long HALF_TIDE = 22200;

    /**
     * Getijverschil van een dag: voor elk heel uur het hoogste min het laagste getijextreem binnen een
     * halve getijperiode ervoor en erna, gemiddeld over de dag (minstens 16 uren: bij een
     * agger of lange eb ligt een hoog- of laagwater soms net buiten dat venster). Zo telt een agger,
     * een dubbel laagwater of een dubbele hoogwaterkop maar één keer, en weegt een dag met twee hoge
     * hoogwaters (dagelijkse ongelijkheid) niet zwaarder dan een dag met één. NaN als het niet kan.
     */
    static double dayRangeExact(List<Extreme> extremes, long start, long end) {
        long sum = 0;
        int count = 0;
        for (long t = start + 1800; t < end; t += 3600) {
            int hi = NONE, lo = NONE;
            for (Extreme e : extremes) {
                if (e.t < t - HALF_TIDE) continue;
                if (e.t > t + HALF_TIDE) break;
                if (e.high) {
                    if (hi == NONE || e.cm > hi) hi = e.cm;
                } else if (lo == NONE || e.cm < lo) {
                    lo = e.cm;
                }
            }
            if (hi == NONE || lo == NONE) continue;
            sum += hi - lo;
            count++;
        }
        return count >= 16 ? (double) sum / count : Double.NaN;
    }

    /** dayRangeExact afgerond op hele cm, of NONE. */
    static int dayRange(List<Extreme> extremes, long start, long end) {
        double r = dayRangeExact(extremes, start, end);
        return Double.isNaN(r) ? NONE : (int) Math.round(r);
    }

    /**
     * Springtij: de dag met het grootste getijverschil vanaf nieuwe of volle maan en de vier dagen erna;
     * bij gelijke waarden de laatste dag. Doodtij: de dag met het kleinste getijverschil vanaf eerste of
     * laatste kwartier en de vier dagen erna; bij gelijke waarden de eerste dag. ranges is het
     * onafgeronde getijverschil per dag (NaN = onbekend).
     */
    static void springNeap(double[] ranges, double[] quarters, boolean[] springs, boolean[] neaps) {
        int n = ranges.length;
        for (int p = 0; p < n; p++) {
            if (Double.isNaN(quarters[p])) continue;
            boolean spring = quarters[p] == 0 || quarters[p] == 0.5;
            int best = -1;
            for (int i = p; i <= Math.min(p + 4, n - 1); i++) {
                if (Double.isNaN(ranges[i])) continue;
                if (best < 0 || (spring ? ranges[i] >= ranges[best] : ranges[i] < ranges[best])) best = i;
            }
            if (best >= 0) {
                if (spring) springs[best] = true;
                else neaps[best] = true;
            }
        }
    }

    /** Nieuwe maan, eerste kwartier, volle maan of laatste kwartier tussen from en to, of NaN. */
    static double quarter(long from, long to) {
        double p0 = WaterData.moonPhase(from), p1 = WaterData.moonPhase(to);
        if (p1 < p0) return 0;  // door nul: nieuwe maan
        for (double q : new double[] {0.25, 0.5, 0.75}) if (p0 < q && p1 >= q) return q;
        return Double.NaN;
    }

    // ---- Bewaren: astronomisch getij verandert niet, hoogstens MAX_FILES maanden ----------------

    static final int MAX_FILES = 48;

    private static File file(String key) {
        String name = Cache.fileName(key);
        return dir == null || name == null ? null : new File(dir, name);
    }

    static List<Extreme> load(String key) {
        File f = file(key);
        if (f == null || !f.isFile()) return null;
        try (DataInputStream in = new DataInputStream(new BufferedInputStream(new FileInputStream(f)))) {
            int n = in.readInt();
            if (n < 0 || n > 10000) return null;
            List<Extreme> out = new ArrayList<>(n);
            for (int i = 0; i < n; i++) out.add(new Extreme(in.readLong(), in.readInt(), in.readBoolean()));
            return out;
        } catch (IOException | RuntimeException e) {
            f.delete();
            return null;
        }
    }

    static void save(List<Extreme> ex, String key) {
        File f = file(key);
        if (f == null) return;
        dir.mkdirs();
        try (DataOutputStream out = new DataOutputStream(new BufferedOutputStream(new FileOutputStream(f)))) {
            out.writeInt(ex.size());
            for (Extreme e : ex) {
                out.writeLong(e.t);
                out.writeInt(e.cm);
                out.writeBoolean(e.high);
            }
        } catch (IOException e) {
            f.delete();
            return;
        }
        File[] files = dir.listFiles();
        if (files == null || files.length <= MAX_FILES) return;
        Arrays.sort(files, new Comparator<File>() {
            @Override
            public int compare(File a, File b) {
                return Long.compare(a.lastModified(), b.lastModified());
            }
        });
        for (int i = 0; i < files.length - MAX_FILES; i++) files[i].delete();
    }
}
