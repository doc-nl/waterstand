package io.github.docnl.waterstand;

import java.util.ArrayList;
import java.util.List;

/**
 * Waterstanden op een vast raster van 10 minuten rond "nu", en de berekeningen
 * daarop (hoog- en laagwater, agger, trend, grenzen, maan). Zelfde logica als
 * src/waterdata.cpp van de ESP32-firmware. Geen Android-code, dus ook op een pc te testen.
 */
public final class WaterData {
    public static final int SLOT_SECONDS = 600;
    public static final int SLOTS_PER_HOUR = 3600 / SLOT_SECONDS;
    public static final int MAX_HOURS = 48;
    public static final int FETCH_HOURS_AHEAD = 48;
    public static final int NOW_SLOT = MAX_HOURS * SLOTS_PER_HOUR;
    public static final int GRID_SLOTS = NOW_SLOT + FETCH_HOURS_AHEAD * SLOTS_PER_HOUR + 1;
    public static final int NO_VALUE = Integer.MIN_VALUE;

    public static final int METING = 0, VERWACHTING = 1, ASTRONOMISCH = 2, SERIES_COUNT = 3;

    public long gridStart;   // UTC epoch-seconden van slot 0
    public long fetchedAt;   // moment van ophalen
    public long fullFetchAt; // moment waarop alle reeksen volledig zijn opgehaald (0 = nooit)
    public final int[][] values = new int[SERIES_COUNT][GRID_SLOTS];
    public long lastMeasurementTime = 0;
    public int lastMeasurement = NO_VALUE;
    public boolean valid = false;
    /** Meetpunt waarvan het astronomisch getij komt als het eigen meetpunt het niet levert, of null. */
    public Stations.Station astroFrom;

    public WaterData(long now) {
        reset(now);
    }

    public void reset(long now) {
        gridStart = (now / SLOT_SECONDS) * SLOT_SECONDS - (long) NOW_SLOT * SLOT_SECONDS;
        fetchedAt = now;
        for (int[] s : values) java.util.Arrays.fill(s, NO_VALUE);
        lastMeasurementTime = 0;
        lastMeasurement = NO_VALUE;
        valid = false;
        fullFetchAt = 0;
        astroFrom = null;
    }

    /**
     * Kopie op een raster rond een nieuw "nu": alle bekende waarden schuiven mee, wat buiten het
     * nieuwe raster valt vervalt. Voor verversen (alleen het nieuwe stuk ophalen) en de cache.
     */
    public static WaterData rebase(WaterData prev, long now) {
        WaterData d = new WaterData(now);
        long shift = prev.gridStart - d.gridStart;
        if (shift % SLOT_SECONDS == 0) {
            // Snelle weg: hele slots verschuiven (bij een heel raster verschil of meer blijft niets over)
            long ks = shift / SLOT_SECONDS;
            if (Math.abs(ks) < GRID_SLOTS) {
                int k = (int) ks;
                int from = Math.max(0, -k), to = Math.min(GRID_SLOTS, GRID_SLOTS - k);
                for (int s = 0; s < SERIES_COUNT; ++s)
                    System.arraycopy(prev.values[s], from, d.values[s], from + k, to - from);
            }
        } else {
            for (int s = 0; s < SERIES_COUNT; ++s)
                for (int i = 0; i < GRID_SLOTS; ++i)
                    if (prev.values[s][i] != NO_VALUE) d.put(s, prev.timeOf(i), prev.values[s][i]);
        }
        if (prev.lastMeasurement != NO_VALUE && prev.lastMeasurementTime >= d.gridStart
                && prev.lastMeasurementTime <= d.gridEnd()) {
            d.lastMeasurementTime = prev.lastMeasurementTime;
            d.lastMeasurement = prev.lastMeasurement;
        }
        d.fullFetchAt = prev.fullFetchAt;
        d.astroFrom = prev.astroFrom;
        d.valid = prev.valid;
        return d;
    }

    /**
     * Vult reeksen die in dit antwoord helemaal ontbreken aan met wat al bekend was. Een leeg antwoord
     * bij een storing wist zo de grafiek en de ingeplande meldingen niet. Geeft terug of er iets is aangevuld.
     */
    boolean vulAan(WaterData prev) {
        if (prev == null || !prev.valid) return false;
        WaterData oud = rebase(prev, fetchedAt);
        boolean aangevuld = false;
        for (int s = 0; s < SERIES_COUNT; ++s) {
            if (hasSeries(s) || !oud.hasSeries(s)) continue;
            System.arraycopy(oud.values[s], 0, values[s], 0, GRID_SLOTS);
            aangevuld = true;
            if (s == METING) {
                lastMeasurement = oud.lastMeasurement;
                lastMeasurementTime = oud.lastMeasurementTime;
            } else if (s == ASTRONOMISCH) {
                astroFrom = oud.astroFrom;
            }
        }
        return aangevuld;
    }

    public long gridEnd() {
        return gridStart + (long) (GRID_SLOTS - 1) * SLOT_SECONDS;
    }

    public long timeOf(int slot) {
        return gridStart + (long) slot * SLOT_SECONDS;
    }

    /** Zet een waarde op het juiste slot; false als het tijdstip buiten het raster valt. */
    public boolean put(int series, long t, double value) {
        // Rijkswaterstaat gebruikt grote getallen (bijv. 999999999) voor ontbrekende waarden. Niet
        // krapper dan 1 km: Epen Geul Cottessen ligt rond 11980 cm NAP.
        if (Double.isNaN(value) || value > 100000 || value < -100000) return false;
        long offset = t - gridStart;
        if (offset < 0) return false;
        long slot = (offset + SLOT_SECONDS / 2) / SLOT_SECONDS;
        if (slot >= GRID_SLOTS) return false;
        int v = (int) Math.round(value);
        values[series][(int) slot] = v;
        if (series == METING && t >= lastMeasurementTime) {
            lastMeasurementTime = t;
            lastMeasurement = v;
        }
        return true;
    }

    /** Of er minstens een waarde van deze reeks is. */
    public boolean hasSeries(int series) {
        for (int v : values[series]) if (v != NO_VALUE) return true;
        return false;
    }

    public int valueAt(int series, int slot) {
        if (slot < 0 || slot >= GRID_SLOTS) return NO_VALUE;
        return values[series][slot];
    }

    /**
     * Gemeten waarde op dit slot; ontbreekt die (gat in de reeks), dan de dichtstbijzijnde
     * meting binnen 20 minuten. NO_VALUE als er daar geen is.
     */
    public int measuredAt(int slot) {
        final int[] ds = {0, -1, 1, -2, 2};
        for (int d : ds) {
            int v = valueAt(METING, slot + d);
            if (v != NO_VALUE) return v;
        }
        return NO_VALUE;
    }

    /** Ligt dit slot in het gemeten verleden (op of voor de laatste meting)? */
    public boolean isMeasuredPast(int slot) {
        int last = lastSlot();
        return last >= 0 && slot <= last;
    }

    /** Slot van de laatste meting, of -1. */
    public int lastSlot() {
        if (lastMeasurement == NO_VALUE) return -1;
        return (int) ((lastMeasurementTime - gridStart + SLOT_SECONDS / 2) / SLOT_SECONDS);
    }

    // ---- Tijd ---------------------------------------------------------------------

    private static long daysFromCivil(int y, int m, int d) {
        y -= m <= 2 ? 1 : 0;
        long era = (y >= 0 ? y : y - 399) / 400;
        long yoe = y - era * 400;
        long doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
        long doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        return era * 146097 + doe - 719468;
    }

    /** "2026-12-02T12:40:00.000+01:00" -> UTC epoch-seconden, of Long.MIN_VALUE bij een ongeldig formaat. */
    public static long parseIsoTime(String s) {
        try {
            int y = Integer.parseInt(s.substring(0, 4));
            int mo = Integer.parseInt(s.substring(5, 7));
            int d = Integer.parseInt(s.substring(8, 10));
            int h = Integer.parseInt(s.substring(11, 13));
            int mi = Integer.parseInt(s.substring(14, 16));
            int sec = Integer.parseInt(s.substring(17, 19));
            if (s.charAt(4) != '-' || s.charAt(7) != '-' || s.charAt(10) != 'T') return Long.MIN_VALUE;
            int p = 19;
            if (p < s.length() && s.charAt(p) == '.') {
                p++;
                while (p < s.length() && Character.isDigit(s.charAt(p))) p++;
            }
            int offset = 0;
            if (p >= s.length()) return Long.MIN_VALUE;
            char c = s.charAt(p);
            if (c == 'Z') {
                // UTC
            } else if (c == '+' || c == '-') {
                int sign = c == '-' ? -1 : 1;
                String rest = s.substring(p + 1).replace(":", "");
                int oh = Integer.parseInt(rest.substring(0, 2));
                int om = Integer.parseInt(rest.substring(2, 4));
                offset = sign * (oh * 3600 + om * 60);
            } else {
                return Long.MIN_VALUE;
            }
            if (mo < 1 || mo > 12 || d < 1 || d > 31 || h > 23 || mi > 59 || sec > 60) return Long.MIN_VALUE;
            return daysFromCivil(y, mo, d) * 86400 + h * 3600L + mi * 60L + sec - offset;
        } catch (RuntimeException e) {
            return Long.MIN_VALUE;
        }
    }

    /** UTC epoch -> "2026-12-02T11:40:00.000+00:00" (formaat dat de API accepteert). */
    public static String formatIsoTime(long t) {
        java.util.Calendar cal = java.util.Calendar.getInstance(java.util.TimeZone.getTimeZone("UTC"));
        cal.setTimeInMillis(t * 1000L);
        return String.format(java.util.Locale.ROOT, "%04d-%02d-%02dT%02d:%02d:%02d.000+00:00",
                cal.get(java.util.Calendar.YEAR), cal.get(java.util.Calendar.MONTH) + 1,
                cal.get(java.util.Calendar.DAY_OF_MONTH), cal.get(java.util.Calendar.HOUR_OF_DAY),
                cal.get(java.util.Calendar.MINUTE), cal.get(java.util.Calendar.SECOND));
    }

    // ---- Hoog- en laagwater -----------------------------------------------------------

    public static final class Tide {
        public boolean valid;
        public long time;
        public int value;

        Tide() {}

        Tide(long time, int value) {
            this.valid = true;
            this.time = time;
            this.value = value;
        }
    }

    public static final class TideInfo {
        public Tide hw = new Tide();
        public Tide lw = new Tide();
        public boolean agger;
        public Tide lw2 = new Tide();
        /** Uit de verwachting; false = te weinig verwachting, dan uit het astronomisch getij. */
        public boolean verwacht;
    }

    private static int plateauEnd(int[] v, int n, int i) {
        int k = i;
        while (k + 1 < n && v[k + 1] == v[i]) ++k;
        return k;
    }

    // Zie waterdata.cpp: extreem aan het begin van een plateau, geeft het middelste slot of -1.
    private static int extremeAt(int[] v, int n, int i, int w, boolean high, int mid, int drop) {
        if (v[i] == NO_VALUE) return -1;
        if (i > 0 && v[i - 1] == v[i]) return -1;
        int k = plateauEnd(v, n, i);
        if (i < 1 || k >= n - 1) return -1;
        if (v[i - 1] == NO_VALUE || v[k + 1] == NO_VALUE) return -1;
        if (high ? !(v[i - 1] < v[i] && v[k + 1] < v[i]) : !(v[i - 1] > v[i] && v[k + 1] > v[i])) return -1;
        for (int j = i - w; j <= k + w; ++j) {
            if (j < 0 || j >= n || v[j] == NO_VALUE) continue;
            if (high ? v[j] > v[i] : v[j] < v[i]) return -1;
        }
        // Aan de goede kant van het midden, of duidelijk hoger (lager) dan het water ervoor en erna.
        // Dat laatste vangt een lage, vlakke top zoals bij Den Helder (+7 terwijl het midden hoger ligt).
        if (high ? v[i] <= mid : v[i] >= mid) {
            if (!prominent(v, n, i, k, high, drop)) return -1;
        }
        return (i + k) / 2;
    }

    /** Zakt (stijgt) het water binnen 6 uur voor en na het plateau i..k minstens drop cm? */
    private static boolean prominent(int[] v, int n, int i, int k, boolean high, int drop) {
        final int span = 6 * SLOTS_PER_HOUR;
        int left = Integer.MIN_VALUE, right = Integer.MIN_VALUE;
        for (int j = Math.max(0, i - span); j < i; ++j)
            if (v[j] != NO_VALUE) left = Math.max(left, high ? v[i] - v[j] : v[j] - v[i]);
        for (int j = k + 1; j <= Math.min(n - 1, k + span); ++j)
            if (v[j] != NO_VALUE) right = Math.max(right, high ? v[i] - v[j] : v[j] - v[i]);
        return left >= drop && right >= drop;
    }

    /**
     * Hoog- en laagwater om te tonen: alleen bij een meetpunt met astronomisch getij.
     * Een rivier zonder getij (Venlo, Lobith) zou anders rimpels van een paar cm als HW/LW tonen.
     */
    public TideInfo shownTides(long now) {
        return hasSeries(ASTRONOMISCH) ? nextTides(now) : new TideInfo();
    }

    /** Eerstvolgend hoog- en laagwater na `now`, uit de verwachting (of het astronomisch getij). */
    public TideInfo nextTides(long now) {
        TideInfo info = new TideInfo();
        int[] v = values[VERWACHTING];
        int filled = 0;
        // Verwachting alleen gebruiken als die de komende 24 uur grotendeels dekt (zoals op de firmware)
        final int window = Math.min(GRID_SLOTS - NOW_SLOT, 24 * SLOTS_PER_HOUR);
        for (int i = NOW_SLOT; i < NOW_SLOT + window; ++i) if (v[i] != NO_VALUE) filled++;
        info.verwacht = filled >= window / 2;
        if (!info.verwacht) v = values[ASTRONOMISCH];

        int lo = Integer.MAX_VALUE, hi = Integer.MIN_VALUE + 1;
        for (int x : v) {
            if (x == NO_VALUE) continue;
            lo = Math.min(lo, x);
            hi = Math.max(hi, x);
        }
        if (lo > hi || hi - lo < 10) return info;
        final int mid = (lo + hi) / 2;
        final int drop = Math.max(20, (hi - lo) / 4);
        long nowSlot = (now - gridStart) / SLOT_SECONDS;

        List<Integer> highs = new ArrayList<>();
        for (int i = 0; i < GRID_SLOTS; ++i) {
            int x = extremeAt(v, GRID_SLOTS, i, 2 * SLOTS_PER_HOUR, true, mid, drop);
            if (x < 0) continue;
            if (!highs.isEmpty() && x - highs.get(highs.size() - 1) < 13 * SLOTS_PER_HOUR / 2) {
                if (v[x] > v[highs.get(highs.size() - 1)]) highs.set(highs.size() - 1, x);
                continue;
            }
            highs.add(x);
        }
        for (int h : highs) {
            if (h > nowSlot) {
                info.hw = new Tide(timeOf(h), v[h]);
                break;
            }
        }

        List<Integer> lows = new ArrayList<>();
        for (int i = 0; i < GRID_SLOTS; ++i) {
            int x = extremeAt(v, GRID_SLOTS, i, 3, false, mid, drop);
            if (x < 0) continue;
            if (!lows.isEmpty() && x - lows.get(lows.size() - 1) < SLOTS_PER_HOUR) {
                if (v[x] < v[lows.get(lows.size() - 1)]) lows.set(lows.size() - 1, x);
                continue;
            }
            lows.add(x);
        }

        for (int k = 0; k < lows.size(); ++k) {
            int i = lows.get(k);
            if (i <= nowSlot || ripple(v, lows, highs, k, nowSlot)) continue;
            i = voorbijRimpel(v, lows, highs, k);
            info.lw = new Tide(timeOf(i), v[i]);
            int pi = period(highs, i);
            for (int m = 0; m < lows.size(); ++m) {
                int lm = lows.get(m);
                if (lm == i || period(highs, lm) != pi) continue;
                // Een agger: twee laagwaters binnen ongeveer 5 uur, niet twee gewone laagwaters.
                if (Math.abs(lm - i) > 5 * SLOTS_PER_HOUR) continue;
                int a = Math.min(lm, i), b = Math.max(lm, i);
                int bump = Integer.MIN_VALUE;
                for (int j = a; j <= b; ++j) if (v[j] != NO_VALUE && v[j] > bump) bump = v[j];
                int higherLow = Math.max(v[a], v[b]);
                if (bump - higherLow >= 5) {
                    info.agger = true;
                    info.lw2 = new Tide(timeOf(lm), v[lm]);
                    break;
                }
            }
            if (!info.agger) {
                for (int m = k + 1; m < lows.size(); ++m) {
                    int lm = lows.get(m);
                    if (period(highs, lm) == pi && v[lm] < info.lw.value) info.lw = new Tide(timeOf(lm), v[lm]);
                }
            }
            break;
        }
        return info;
    }

    /**
     * Is laagwater k maar een rimpel na het echte laagwater? Dan was er in dezelfde periode, hooguit 5 uur
     * eerder, al een minstens zo laag laagwater, met een bult van minder dan 5 cm ertussen (geen agger).
     */
    private static boolean ripple(int[] v, List<Integer> lows, List<Integer> highs, int k, long nowSlot) {
        int i = lows.get(k);
        for (int m = 0; m < k; ++m) {
            int e = lows.get(m);
            if (e > nowSlot || i - e > 5 * SLOTS_PER_HOUR || v[e] > v[i] || period(highs, e) != period(highs, i)) continue;
            int bump = v[i];
            for (int j = e; j <= i; ++j) if (v[j] != NO_VALUE && v[j] > bump) bump = v[j];
            if (bump - v[i] < 5) return true;
        }
        return false;
    }

    /**
     * Zakt het water na laagwater k nog verder, met een bult van minder dan 5 cm ertussen (geen agger)?
     * Dan is k maar een rimpel en geldt het laagste punt erna.
     */
    private static int voorbijRimpel(int[] v, List<Integer> lows, List<Integer> highs, int k) {
        int i = lows.get(k);
        for (int m = k + 1; m < lows.size(); ++m) {
            int lm = lows.get(m);
            if (period(highs, lm) != period(highs, i)) break;
            int bump = v[i];
            for (int j = i; j <= lm; ++j) if (v[j] != NO_VALUE && v[j] > bump) bump = v[j];
            if (bump - v[i] >= 5) break;
            if (v[lm] < v[i]) i = lm;
        }
        return i;
    }

    private static int period(List<Integer> highs, int i) {
        int p = 0;
        while (p < highs.size() && highs.get(p) < i) ++p;
        return p;
    }

    // ---- Maan ---------------------------------------------------------------------------

    /** Maanfase: 0 = nieuw, 0,25 = eerste kwartier, 0,5 = vol, 0,75 = laatste kwartier (Meeus h. 48). */
    public static double moonPhase(long t) {
        final double toRad = Math.PI / 180.0;
        double T = ((double) t / 86400.0 + 2440587.5 - 2451545.0) / 36525.0;
        double D = 297.8501921 + 445267.1114034 * T;
        double M = 357.5291092 + 35999.0502909 * T;
        double Mp = 134.9633964 + 477198.8675055 * T;
        double i = 180.0 - D - 6.289 * Math.sin(Mp * toRad) + 2.100 * Math.sin(M * toRad)
                - 1.274 * Math.sin((2 * D - Mp) * toRad) - 0.658 * Math.sin(2 * D * toRad)
                - 0.214 * Math.sin(2 * Mp * toRad) - 0.110 * Math.sin(D * toRad);
        double p = ((180.0 - i) / 360.0) % 1.0;
        return p < 0 ? p + 1.0 : p;
    }

    public static double moonIllumination(double phase) {
        return (1.0 - Math.cos(2.0 * Math.PI * phase)) / 2.0;
    }

    public static final double SYNODIC = 29.530588853;

    /** Springtij (+1), doodtij (-1) of daartussen (0). */
    public static int springNeap(long t) {
        double half = moonPhase(t) * SYNODIC;
        double sinceSyzygy = half % (SYNODIC / 2);
        double sinceQuarter = (half + SYNODIC / 4) % (SYNODIC / 2);
        if (sinceSyzygy >= 1.0 && sinceSyzygy <= 4.0) return 1;
        if (sinceQuarter >= 1.0 && sinceQuarter <= 4.0) return -1;
        return 0;
    }

    // ---- Grenzen en trend -----------------------------------------------------------------

    public static final class Exceedance {
        public boolean active, expected;
        public long time;
        public int peak = Integer.MIN_VALUE;
    }

    /** Eerste moment vanaf de laatste meting waarop meting of verwachting op of boven `level` komt. */
    public Exceedance checkLevel(int level) {
        Exceedance e = new Exceedance();
        if (!valid) return e;
        if (lastMeasurement != NO_VALUE && lastMeasurement >= level) {
            e.active = true;
            e.time = lastMeasurementTime;
            e.peak = lastMeasurement;
        }
        long start = lastMeasurement != NO_VALUE
                ? (lastMeasurementTime - gridStart + SLOT_SECONDS / 2) / SLOT_SECONDS : NOW_SLOT;
        if (start < 0) start = 0;
        for (int i = (int) start; i < GRID_SLOTS; ++i) {
            int v = values[VERWACHTING][i];
            if (v == NO_VALUE || v < level) continue;
            if (!e.active && !e.expected) e.time = timeOf(i);
            e.expected = true;
            if (v > e.peak) e.peak = v;
        }
        return e;
    }

    /**
     * Eerste moment vanaf de laatste meting waarop meting of verwachting op of onder `level`
     * komt (verlaagde waterstand); peak is dan het laagste punt.
     */
    public Exceedance checkBelow(int level) {
        Exceedance e = new Exceedance();
        if (!valid) return e;
        if (lastMeasurement != NO_VALUE && lastMeasurement <= level) {
            e.active = true;
            e.time = lastMeasurementTime;
            e.peak = lastMeasurement;
        }
        long start = lastMeasurement != NO_VALUE
                ? (lastMeasurementTime - gridStart + SLOT_SECONDS / 2) / SLOT_SECONDS : NOW_SLOT;
        if (start < 0) start = 0;
        for (int i = (int) start; i < GRID_SLOTS; ++i) {
            int v = values[VERWACHTING][i];
            if (v == NO_VALUE || v > level) continue;
            if (!e.active && !e.expected) {
                e.time = timeOf(i);
                e.peak = v;
            }
            e.expected = true;
            if (v < e.peak) e.peak = v;
        }
        return e;
    }

    /** Verandering in cm per uur van de meting, of NO_VALUE. */
    public int ratePerHour() {
        int last = lastSlot();
        if (last < 0) return NO_VALUE;
        int prev = valueAt(METING, last - SLOTS_PER_HOUR);
        if (prev == NO_VALUE) return NO_VALUE;
        return lastMeasurement - prev;
    }
}
