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
     * Zet de dagen van de getijkalender (getijverschil, springtij en doodtij) op de dagen vanaf
     * dayStarts[0]; dayStarts heeft één element meer dan het aantal dagen. Zo noemen maanscherm,
     * hoofdscherm en kalender altijd dezelfde dag.
     */
    static Info compute(String code, long[] dayStarts, int today, List<GetijKalender.Day> days) {
        int n = dayStarts.length - 1;
        if (n <= 0 || today < 0 || today >= n) return null;
        Map<Long, GetijKalender.Day> byStart = new HashMap<>();
        for (GetijKalender.Day d : days) byStart.put(d.start, d);
        int[] ranges = new int[n];
        int knownCount = 0, spring = -1, neap = -1;
        long knownSum = 0;
        for (int i = 0; i < n; ++i) {
            GetijKalender.Day d = byStart.get(dayStarts[i]);
            ranges[i] = d == null ? NONE : d.range;
            if (d == null) continue;
            if (i >= today && d.spring && spring < 0) spring = i;
            if (i >= today && d.neap && neap < 0) neap = i;
            if (d.range == NONE) continue;
            knownSum += d.range;
            knownCount++;
        }
        if (knownCount < 7) return null;
        int mean = (int) Math.round((double) knownSum / knownCount);
        long[] starts = new long[n];
        System.arraycopy(dayStarts, 0, starts, 0, n);
        return new Info(code, starts, ranges, today, mean, spring, neap);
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


    /**
     * Haalt de maanden van de getijkalender op die de dagen raken (klein, en daarna op schijf) en
     * zet het getijverschil per dag op een rij. null als er geen getij is. Blokkeert: niet op de
     * hoofdthread aanroepen.
     */
    public static Info load(String code, boolean msl, long now, TimeZone tz) throws IOException {
        long[] starts = dayStarts(now, tz);
        String key = code + "|" + starts[DAYS_BACK];
        synchronized (CACHE) {
            if (CACHE.containsKey(key)) return CACHE.get(key);
        }
        List<GetijKalender.Day> days = new ArrayList<>();
        Calendar c = Calendar.getInstance(tz);
        c.setTimeInMillis(starts[0] * 1000L);
        c.set(Calendar.DAY_OF_MONTH, 1);
        while (c.getTimeInMillis() / 1000L < starts[starts.length - 1]) {
            GetijKalender.Month mo = GetijKalender.month(code, msl, c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1);
            if (mo != null) days.addAll(mo.days);
            c.add(Calendar.MONTH, 1);
        }
        Info info = compute(code, starts, DAYS_BACK, days);
        if (info != null) {
            synchronized (CACHE) {
                CACHE.put(key, info);
            }
        }
        return info;
    }
}
