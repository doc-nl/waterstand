package io.github.docnl.waterstand;

import java.io.IOException;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.TimeZone;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Getijverschil per dag, een maand vooruit, uit het astronomisch getij van Rijkswaterstaat:
 * vandaag tegenover gemiddeld, en de eerstvolgende springtij- en doodtijdag bij dit meetpunt.
 * Die vallen een paar dagen na nieuwe/volle maan en de kwartieren, en hoeveel precies verschilt
 * per plek; daarom uit het getij zelf in plaats van uit de maanstand. Zelfde logica als
 * GetijMaand.swift van de iOS-app.
 */
public final class GetijMaand {
    private GetijMaand() {}

    /** Dagen terug (om een springtij van gisteren niet voor een van vandaag te houden) en vooruit. */
    static final int DAYS_BACK = 5, DAYS_AHEAD = 30;
    static final int SLOT = 600;
    /** Halve getijperiode (6 u 12 min): het venster rond elk uur bevat één hoog- en één laagwater. */
    static final int HALF_WINDOW_SLOTS = 37;
    static final int NONE = Integer.MIN_VALUE;

    public static final class Info {
        public final String code;
        /** Begin (lokale middernacht) van elke dag; ranges hoort erbij. */
        public final long[] dayStarts;
        /** Gemiddeld getijverschil per dag in cm (hoogwater min laagwater), NONE als onbekend. */
        public final int[] ranges;
        /** Index van vandaag; spring/neap: eerstvolgende springtij- en doodtijdag, of -1. */
        public final int today, mean, spring, neap;

        Info(String code, long[] dayStarts, int[] ranges, int today, int mean, int spring, int neap) {
            this.code = code;
            this.dayStarts = dayStarts;
            this.ranges = ranges;
            this.today = today;
            this.mean = mean;
            this.spring = spring;
            this.neap = neap;
        }

        public int todayRange() {
            return ranges[today];
        }

        /** Te weinig getij om over springtij en doodtij te praten (bovenrivieren, meren). */
        public boolean tidal() {
            return mean >= 10;
        }

        public int known() {
            int n = 0;
            for (int r : ranges) if (r != NONE) n++;
            return n;
        }
    }

    /**
     * Rekent het getijverschil per dag uit een reeks op een raster van 10 minuten vanaf t0
     * (ontbrekend = WaterData.NO_VALUE). dayStarts heeft één element meer dan het aantal dagen.
     */
    static Info compute(String code, long t0, int[] values, long[] dayStarts, int today) {
        int n = dayStarts.length - 1;
        if (n <= 0 || today < 0 || today >= n) return null;
        int[] ranges = new int[n];
        int knownCount = 0;
        long knownSum = 0;
        for (int d = 0; d < n; ++d) {
            ranges[d] = NONE;
            long sum = 0;
            int count = 0;
            for (long t = dayStarts[d] + 1800; t < dayStarts[d + 1]; t += 3600) {
                int r = rangeAround(t, t0, values);
                if (r != NONE) {
                    sum += r;
                    count++;
                }
            }
            // Minstens 20 van de (meestal) 24 uren, anders is het daggemiddelde scheef
            if (count >= 20) {
                ranges[d] = (int) Math.round((double) sum / count);
                knownSum += ranges[d];
                knownCount++;
            }
        }
        if (knownCount < 7) return null;
        int mean = (int) Math.round((double) knownSum / knownCount);
        // Springtij: hoogste hoogwater vanaf nieuwe/volle maan en de vier dagen erna; doodtij: laagste
        // hoogwater vanaf eerste/laatste kwartier en de vier dagen erna (zelfde regel als de getijkalender)
        List<List<GetijKalender.Extreme>> perDay = new ArrayList<>();
        for (int d = 0; d < n; ++d) perDay.add(new ArrayList<GetijKalender.Extreme>());
        for (GetijKalender.Extreme e : GetijKalender.detect(values, t0)) {
            for (int d = 0; d < n; ++d) {
                if (e.t >= dayStarts[d] && e.t < dayStarts[d + 1]) {
                    perDay.get(d).add(e);
                    break;
                }
            }
        }
        double[] quarters = new double[n];
        for (int d = 0; d < n; ++d) quarters[d] = GetijKalender.quarter(dayStarts[d], dayStarts[d + 1]);
        boolean[] springs = new boolean[n], neaps = new boolean[n];
        GetijKalender.springNeap(perDay, quarters, springs, neaps);
        int spring = -1, neap = -1;
        for (int d = n - 1; d >= today; --d) {
            if (springs[d]) spring = d;
            if (neaps[d]) neap = d;
        }
        long[] starts = new long[n];
        System.arraycopy(dayStarts, 0, starts, 0, n);
        return new Info(code, starts, ranges, today, mean, spring, neap);
    }


    /** Hoogste min laagste waarde in een halve getijperiode voor en na t, of NONE bij gaten. */
    static int rangeAround(long t, long t0, int[] values) {
        int c = (int) ((t - t0) / SLOT);
        int a = c - HALF_WINDOW_SLOTS, b = c + HALF_WINDOW_SLOTS;
        if (a < 0 || b >= values.length) return NONE;
        int lo = Integer.MAX_VALUE, hi = Integer.MIN_VALUE + 1, missing = 0;
        for (int i = a; i <= b; ++i) {
            int v = values[i];
            if (v == WaterData.NO_VALUE) {
                missing++;
                continue;
            }
            lo = Math.min(lo, v);
            hi = Math.max(hi, v);
        }
        if (missing > 6 || hi < lo) return NONE;
        return hi - lo;
    }

    /** Zet een antwoord van Rijkswaterstaat op het raster vanaf t0. */
    static int[] parse(String payload, long t0, int count) throws JSONException {
        int[] out = new int[count];
        java.util.Arrays.fill(out, WaterData.NO_VALUE);
        JSONObject doc = new JSONObject(payload);
        JSONArray lijst = doc.optJSONArray("WaarnemingenLijst");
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
                long k = (t - t0) / SLOT;
                double v = mw.getDouble("Waarde_Numeriek");
                if ((t - t0) % SLOT == 0 && k >= 0 && k < count && Math.abs(v) < 100000) out[(int) k] = (int) Math.round(v);
            }
        }
        return out;
    }

    /** Begin van elke dag van DAYS_BACK terug tot DAYS_AHEAD vooruit, plus het eind van de laatste. */
    static long[] dayStarts(long now, TimeZone tz) {
        Calendar cal = Calendar.getInstance(tz);
        cal.setTimeInMillis(now * 1000L);
        cal.set(Calendar.HOUR_OF_DAY, 0);
        cal.set(Calendar.MINUTE, 0);
        cal.set(Calendar.SECOND, 0);
        cal.set(Calendar.MILLISECOND, 0);
        cal.add(Calendar.DAY_OF_MONTH, -DAYS_BACK);
        long[] r = new long[DAYS_BACK + DAYS_AHEAD + 1];
        for (int k = 0; k < r.length; ++k) {
            r[k] = cal.getTimeInMillis() / 1000L;
            cal.add(Calendar.DAY_OF_MONTH, 1);
        }
        return r;
    }

    private static final Map<String, Info> CACHE = new HashMap<>();

    /** Wat load vandaag al voor dit meetpunt ophaalde, zonder iets op te halen (null als nog niet). */
    public static Info cached(String code, long now, TimeZone tz) {
        String key = code + "|" + dayStarts(now, tz)[DAYS_BACK];
        synchronized (CACHE) {
            return CACHE.get(key);
        }
    }

    /**
     * Haalt het astronomisch getij van ruim een maand op (ongeveer 1,7 MB, één keer per dag per
     * meetpunt; daarna uit het geheugen) en rekent het getijverschil uit. null als er geen is.
     * Blokkeert: niet op de hoofdthread aanroepen.
     */
    public static Info load(String code, long now, TimeZone tz) throws IOException {
        long[] starts = dayStarts(now, tz);
        String key = code + "|" + starts[DAYS_BACK];
        synchronized (CACHE) {
            if (CACHE.containsKey(key)) return CACHE.get(key);
        }
        long margin = (long) (HALF_WINDOW_SLOTS + 1) * SLOT;
        long t0 = (starts[0] - margin) / SLOT * SLOT;
        long t1 = starts[starts.length - 1] + margin;
        String payload;
        try {
            payload = Rws.post(Rws.requestBody(code, WaterData.ASTRONOMISCH, t0, t1), "astronomisch");
        } catch (JSONException e) {
            throw new Rws.RwsException("astronomisch: " + L.t("aanvraag mislukt"));
        }
        if (payload == null) return null;
        Info info;
        try {
            info = compute(code, t0, parse(payload, t0, (int) ((t1 - t0) / SLOT) + 1), starts, DAYS_BACK);
        } catch (JSONException e) {
            throw new Rws.RwsException("astronomisch: " + L.t("onleesbaar antwoord"));
        }
        if (info != null) {
            synchronized (CACHE) {
                CACHE.put(key, info);
            }
        }
        return info;
    }
}
