package io.github.docnl.waterstand;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TimeZone;
import java.util.concurrent.Callable;
import java.util.concurrent.Future;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Rekenmodel en gegevens van de stromingplanner (test): van de Prins Clausbrug (Wantijzijde) in
 * Dordrecht naar de monding van de Dordtsche Kil bij Bruggehof, en terug. De tocht wordt minuut
 * voor minuut "gevaren" met de stroomverwachting van Rijkswaterstaat per traject en de
 * windverwachting. Zelfde logica als Vaarplanner.swift en VaarplannerData.swift van de iOS-app.
 */
public final class Vaarplanner {
    private Vaarplanner() {}

    // ---- Route ----------------------------------------------------------------------------

    static final class Segment {
        final String name;
        final double km;
        /** Code van het RWSOS-meetpunt voor de stroom. */
        final String station;
        /** Kompasrichting (graden) waarheen de ebstroom op dit traject loopt. */
        final double ebbTo;
        /** Teken van de eb in de RWSOS-verwachting als het niet uit de data blijkt. */
        final double ebbSignDefault;

        Segment(String name, double km, String station, double ebbTo, double ebbSignDefault) {
            this.name = name;
            this.km = km;
            this.station = station;
            this.ebbTo = ebbTo;
            this.ebbSignDefault = ebbSignDefault;
        }
    }

    /** Trajecten van Dordrecht naar de Kilmonding. Lengtes zijn schattingen van de kaart. */
    static final Segment[] ROUTE = {
        new Segment("Beneden-Merwede", 1.0, "pape", 270, 1),
        new Segment("Oude Maas", 4.0, "DORD", 235, -1),
        new Segment("Dordtsche Kil", 9.0, "SGRA", 180, -1),
    };
    static final String[] STATION_CODES = {"pape", "DORD", "SGRA"};
    /** Hoe ver de planner vooruit kijkt (vertrektijden). */
    static final int HORIZON_HOURS = 48;
    /** Plaats voor wind en zon: midden op de route. */
    static final double LAT = 51.78, LON = 4.64;

    /** Stroom op het Wantij bij de Prins Clausbrug, geschat uit die van de Beneden-Merwede. */
    static String wantijAt(Input data, long t) {
        Series s = data.current.get("pape");
        if (s == null) return null;
        double v = s.value(t);
        if (Double.isNaN(v)) return null;
        double ebb = v * s.ebbSign(1);
        if (Math.abs(ebb) < 0.05) return L.t("Wantij bij de Prins Clausbrug: stil water (kentering, geschat)");
        return ebb > 0 ? L.t("Wantij bij de Prins Clausbrug: eb, het water loopt naar de Merwede (geschat)")
                : L.t("Wantij bij de Prins Clausbrug: vloed, het water loopt het Wantij in (geschat)");
    }

    // ---- Prins Hendrikbrug (Wantij) ----------------------------------------------------------

    /** Doorvaarthoogte gesloten (beweegbaar deel) bij het referentiepeil. */
    static final double BRIDGE_CLEARANCE = 4.2;
    /** Bediening op afroep (om xx:10 en xx:40), in minuten na middernacht. */
    static final int[][] BRIDGE_WINDOWS = {{8 * 60, 12 * 60}, {12 * 60 + 30, 18 * 60}, {18 * 60 + 30, 21 * 60 + 30}};

    static boolean bridgeOperates(long t) {
        Calendar c = Calendar.getInstance();
        c.setTimeInMillis(t * 1000L);
        int m = c.get(Calendar.HOUR_OF_DAY) * 60 + c.get(Calendar.MINUTE);
        for (int[] w : BRIDGE_WINDOWS) if (m >= w[0] && m < w[1]) return true;
        return false;
    }

    // ---- Gegevens ------------------------------------------------------------------------------

    /** Tijdreeks met lineaire interpolatie; NaN buiten de reeks. */
    static final class Series {
        final List<Long> t = new ArrayList<>();
        final List<Double> v = new ArrayList<>();

        boolean isEmpty() {
            return t.isEmpty();
        }

        long last() {
            return t.get(t.size() - 1);
        }

        double value(long time) {
            if (t.isEmpty() || time < t.get(0) || time > last()) return Double.NaN;
            int lo = 0, hi = t.size() - 1;
            while (hi - lo > 1) {
                int mid = (lo + hi) / 2;
                if (t.get(mid) <= time) lo = mid;
                else hi = mid;
            }
            if (t.get(hi).equals(t.get(lo))) return v.get(lo);
            double f = (double) (time - t.get(lo)) / (t.get(hi) - t.get(lo));
            return v.get(lo) + (v.get(hi) - v.get(lo)) * f;
        }

        /** Teken van de eb: in rivieren duurt de eb langer dan de vloed. */
        double ebbSign(double d) {
            int pos = 0, neg = 0;
            for (double x : v) {
                if (x > 0.05) pos++;
                else if (x < -0.05) neg++;
            }
            if (pos == neg) return d;
            return pos > neg ? 1 : -1;
        }
    }

    static final class Wind {
        final List<Long> t = new ArrayList<>();
        final List<Double> speed = new ArrayList<>(), gust = new ArrayList<>(), dirFrom = new ArrayList<>();

        /** {snelheid m/s, vlagen m/s, richting waar hij vandaan komt}, of null. */
        double[] at(long time) {
            if (t.isEmpty() || time < t.get(0) - 1800 || time > t.get(t.size() - 1) + 1800) return null;
            int best = 0;
            for (int i = 0; i < t.size(); ++i) if (Math.abs(t.get(i) - time) < Math.abs(t.get(best) - time)) best = i;
            return new double[] {speed.get(best), gust.get(best), dirFrom.get(best)};
        }
    }

    static final class Input {
        final Map<String, Series> current = new HashMap<>();
        Series level = new Series();  // verwachte waterstand Dordrecht in m NAP
        Wind wind = new Wind();
        long fetchedAt;
        /** Meldingen over ontbrekende gegevens die de planner heeft opgevangen. */
        final List<String> notes = new ArrayList<>();
    }

    // ---- Instellingen --------------------------------------------------------------------------

    static final class Settings {
        double speedKmh = 10.0;
        double boatHeight = 1.5;
        double refLevel = 1.97;  // m NAP, referentiepeil van de doorvaarthoogte
        int windAgainstBft = 4;
        int windAnyBft = 5;
    }

    // ---- Tocht -----------------------------------------------------------------------------------

    static final int GOOD = 0, FAIR = 1, POOR = 2;

    static final class Leg {
        final Segment segment;
        final long start, end;
        /** Gemiddelde stroom langs de vaarrichting in m/s (+ = mee, − = tegen). */
        final double along;
        final int windBft;  // -1 = onbekend
        final double windFrom;
        final boolean windAgainst, tooStrong;

        Leg(Segment segment, long start, long end, double along, int windBft, double windFrom, boolean windAgainst,
            boolean tooStrong) {
            this.segment = segment;
            this.start = start;
            this.end = end;
            this.along = along;
            this.windBft = windBft;
            this.windFrom = windFrom;
            this.windAgainst = windAgainst;
            this.tooStrong = tooStrong;
        }
    }

    static final class Trip {
        final long depart, arrive;
        final List<Leg> legs;
        List<String> warnings = new ArrayList<>();
        int rating = GOOD;
        boolean dark;
        long bridgeTime;
        boolean bridgeOpen = true;
        double bridgeClearance = Double.NaN;

        Trip(long depart, long arrive, List<Leg> legs) {
            this.depart = depart;
            this.arrive = arrive;
            this.legs = legs;
        }

        int minutes() {
            return (int) ((arrive - depart + 30) / 60);
        }
    }

    static int bft(double ms) {
        double[] limits = {0.3, 1.6, 3.4, 5.5, 8.0, 10.8, 13.9, 17.2, 20.8, 24.5, 28.5, 32.7};
        int b = 0;
        for (double l : limits) if (ms >= l) b++;
        return b;
    }

    static String compass(double deg) {
        String[] names = {"N", "NO", "O", "ZO", "Z", "ZW", "W", "NW"};
        int i = (int) Math.floor(((deg % 360) + 360 + 22.5) / 45) % 8;
        return L.t(names[i]);
    }

    static double angleDiff(double a, double b) {
        double d = Math.abs((a - b) % 360);
        return d > 180 ? 360 - d : d;
    }

    /** Vaart de route vanaf depart; true = naar de Kil. null als de verwachting niet ver genoeg reikt. */
    static Trip trip(Input data, Settings s, boolean toKil, long depart) {
        double v = s.speedKmh / 3.6;
        List<Segment> segs = new ArrayList<>();
        Collections.addAll(segs, ROUTE);
        if (!toKil) Collections.reverse(segs);
        double t = depart;
        List<Leg> legs = new ArrayList<>();
        for (Segment seg : segs) {
            Series series = data.current.get(seg.station);
            if (series == null || series.isEmpty()) return null;
            double sign = series.ebbSign(seg.ebbSignDefault);
            double remaining = seg.km * 1000;
            double start = t, sumAlong = 0;
            int n = 0;
            boolean tooStrong = false;
            while (remaining > 0) {
                double cur = series.value((long) t);
                if (Double.isNaN(cur)) return null;
                double ebb = cur * sign;
                double along = toKil ? ebb : -ebb;
                sumAlong += along;
                n++;
                double gs = v + along;
                if (gs < 0.5) {
                    gs = 0.5;
                    tooStrong = true;
                }
                if (gs * 60 >= remaining) {
                    t += remaining / gs;
                    remaining = 0;
                } else {
                    remaining -= gs * 60;
                    t += 60;
                }
                if (t - depart > 12 * 3600) return null;
            }
            long mid = (long) ((start + t) / 2);
            double avg = sumAlong / Math.max(1, n);
            int bftV = -1;
            double from = Double.NaN;
            boolean against = false;
            double[] w = data.wind.at(mid);
            if (w != null) {
                bftV = bft(w[0]);
                from = w[2];
                if (Math.abs(avg) >= 0.2) {
                    // richting waarheen de stroom loopt; wind tegen stroom = wind komt uit die richting
                    boolean ebbFlows = (avg > 0) == toKil;
                    double flowTo = ebbFlows ? seg.ebbTo : (seg.ebbTo + 180) % 360;
                    against = angleDiff(w[2], flowTo) <= 60;
                }
            }
            legs.add(new Leg(seg, (long) start, (long) t, avg, bftV, from, against, tooStrong));
        }
        Trip trip = new Trip(depart, (long) t, legs);
        // Prins Hendrikbrug ligt bij het startpunt in Dordrecht
        trip.bridgeTime = toKil ? depart : trip.arrive;
        trip.bridgeOpen = bridgeOperates(trip.bridgeTime);
        double lvl = data.level.value(trip.bridgeTime);
        if (!Double.isNaN(lvl)) trip.bridgeClearance = BRIDGE_CLEARANCE + (s.refLevel - lvl);
        return trip;
    }

    /** Alle vertrektijden in stappen van 10 minuten, met beoordeling. */
    static List<Trip> trips(Input data, Settings s, boolean toKil, long from) {
        List<Trip> out = new ArrayList<>();
        long end = from + HORIZON_HOURS * 3600L;
        for (long t = (from + 599) / 600 * 600; t < end; t += 600) {
            Trip tr = trip(data, s, toKil, t);
            if (tr != null) out.add(tr);
            else if (!out.isEmpty()) break;
        }
        if (out.isEmpty()) return out;
        int fastest = Integer.MAX_VALUE;
        for (Trip tr : out) fastest = Math.min(fastest, tr.minutes());
        TimeZone tz = TimeZone.getDefault();
        for (Trip tr : out) rate(tr, fastest, s, tz);
        return out;
    }

    private static void rate(Trip tr, int fastest, Settings s, TimeZone tz) {
        int r = GOOD;
        List<String> w = new ArrayList<>();
        // Beoordeling op extra vaartijd t.o.v. de snelste tocht in de komende 48 uur
        int extra = tr.minutes() - fastest;
        if (extra > 45) r = POOR;
        else if (extra > 20) r = FAIR;
        boolean strong = false;
        int maxBft = 0;
        Leg againstLeg = null;
        for (Leg l : tr.legs) {
            if (l.tooStrong) strong = true;
            maxBft = Math.max(maxBft, l.windBft);
            if (againstLeg == null && l.windAgainst && l.windBft >= s.windAgainstBft) againstLeg = l;
        }
        if (strong) {
            r = POOR;
            w.add(L.t("Stroom tegen is sterker dan de boot vaart"));
        }
        if (maxBft >= s.windAnyBft) {
            r = POOR;
            w.add(L.t("Wind {0} Bft", maxBft));
        } else if (againstLeg != null) {
            r = Math.max(r, FAIR);
            w.add(L.t("Wind tegen stroom op {0} ({1} Bft)", againstLeg.segment.name, againstLeg.windBft));
        }
        if (!Double.isNaN(tr.bridgeClearance) && s.boatHeight > tr.bridgeClearance) {
            if (!tr.bridgeOpen) {
                r = POOR;
                w.add(L.t("Prins Hendrikbrug draait dan niet en de doorvaarthoogte is {0} m", dec1(tr.bridgeClearance)));
            } else {
                w.add(L.t("Prins Hendrikbrug moet open (op afroep, om xx:10 en xx:40)"));
            }
        }
        Astro.RiseSet sun1 = Astro.sun(tr.depart, LAT, LON, tz), sun2 = Astro.sun(tr.arrive, LAT, LON, tz);
        boolean darkStart = sun1.rise > 0 && sun1.set > 0 && (tr.depart < sun1.rise || tr.depart > sun1.set);
        boolean darkEnd = sun2.rise > 0 && sun2.set > 0 && (tr.arrive < sun2.rise || tr.arrive > sun2.set);
        if (darkStart || darkEnd) {
            tr.dark = true;  // de nacht staat grijs in de grafiek; geen slechtere kleur
            w.add(darkStart && darkEnd ? L.t("In het donker") : L.t("Deels in het donker"));
        }
        tr.rating = r;
        tr.warnings = w;
    }

    static String dec1(double v) {
        return L.decimaal("%.1f", v);
    }

    /** Laatste vertrektijd waarmee je uiterlijk om target aankomt. */
    static Trip latestDeparture(List<Trip> trips, long target) {
        Trip r = null;
        for (Trip t : trips) if (t.arrive <= target) r = t;
        return r;
    }

    /** Beste tocht met vertrek tussen from en to: eerst de kleur, dan de snelste, dan de vroegste. */
    static Trip best(List<Trip> trips, long from, long to, boolean daylightOnly) {
        List<Trip> pool = new ArrayList<>();
        for (Trip t : trips) if (t.depart >= from && t.depart <= to && (!daylightOnly || !t.dark)) pool.add(t);
        Trip fastest = null;
        for (Trip t : pool) {
            if (fastest == null || t.rating < fastest.rating
                    || (t.rating == fastest.rating && (t.minutes() < fastest.minutes()
                    || (t.minutes() == fastest.minutes() && t.depart < fastest.depart)))) fastest = t;
        }
        if (fastest == null) return null;
        // Het dal is vaak 1,5 à 2 uur vrijwel vlak: neem het midden van het dal, niet het vroegste vertrek
        List<Trip> run = plateau(pool, fastest, 1);
        return run.get(run.size() / 2);
    }

    /** Aaneengesloten vertrektijden rond trip met dezelfde kleur en hooguit slack minuten langer onderweg. */
    static List<Trip> plateau(List<Trip> trips, Trip trip, int slack) {
        List<Trip> sorted = new ArrayList<>(trips);
        Collections.sort(sorted, new Comparator<Trip>() {
            @Override
            public int compare(Trip a, Trip b) {
                return Long.compare(a.depart, b.depart);
            }
        });
        int i = -1;
        for (int k = 0; k < sorted.size(); ++k) if (sorted.get(k).depart == trip.depart) i = k;
        List<Trip> r = new ArrayList<>();
        if (i < 0) {
            r.add(trip);
            return r;
        }
        int lo = i, hi = i;
        while (lo > 0 && ok(sorted.get(lo - 1), trip, slack) && sorted.get(lo).depart - sorted.get(lo - 1).depart <= 900) lo--;
        while (hi < sorted.size() - 1 && ok(sorted.get(hi + 1), trip, slack)
                && sorted.get(hi + 1).depart - sorted.get(hi).depart <= 900) hi++;
        return new ArrayList<>(sorted.subList(lo, hi + 1));
    }

    private static boolean ok(Trip t, Trip ref, int slack) {
        return t.rating == ref.rating && t.minutes() <= ref.minutes() + slack;
    }

    /** Valt het vertrek vlak na zonsopkomst (binnen 20 minuten)? */
    static boolean justAfterSunrise(long t) {
        Astro.RiseSet sun = Astro.sun(t, LAT, LON, TimeZone.getDefault());
        return sun.rise > 0 && t >= sun.rise && t - sun.rise <= 20 * 60;
    }

    // ---- Ophalen ----------------------------------------------------------------------------------

    static final String RWSOS = "https://rwsos.rws.nl/wb-api/dd/2.0/timeseries";
    static final String LEVEL_STATION = "dordrecht.oudemaas.benedenmerwede";
    /** Vervanger als een stroompunt niet te krijgen is: het dichtstbijzijnde andere punt. */
    static final Map<String, String> SUBSTITUTE = new HashMap<>();
    static final Map<String, String> STATION_NAMES = new LinkedHashMap<>();

    static {
        SUBSTITUTE.put("pape", "DORD");
        SUBSTITUTE.put("DORD", "pape");
        SUBSTITUTE.put("SGRA", "DORD");
        STATION_NAMES.put("pape", "Beneden-Merwede");
        STATION_NAMES.put("DORD", "Oude Maas");
        STATION_NAMES.put("SGRA", "Dordtsche Kil");
    }

    /** Map voor de reserve-stroomverwachting; zet de app (cacheDir). */
    static File cacheDir;

    /** Haalt alles op (blokkeert). Eén stroompunt dat niet antwoordt laat de planner niet falen. */
    static Input fetch(final long now) throws IOException {
        Input d = new Input();
        d.fetchedAt = now;
        Map<String, Future<Series>> fut = new LinkedHashMap<>();
        for (final String code : STATION_CODES) {
            fut.put(code, Rws.POOL.submit(new Callable<Series>() {
                @Override
                public Series call() throws IOException {
                    return currentWithRetry(code, now);
                }
            }));
        }
        Future<Series> level = Rws.POOL.submit(new Callable<Series>() {
            @Override
            public Series call() {
                try {
                    return level(now);
                } catch (Exception e) {
                    return new Series();
                }
            }
        });
        Map<String, String> failed = new HashMap<>();
        for (Map.Entry<String, Future<Series>> e : fut.entrySet()) {
            try {
                d.current.put(e.getKey(), e.getValue().get());
            } catch (Exception ex) {
                Throwable c = ex.getCause() != null ? ex.getCause() : ex;
                failed.put(e.getKey(), c.getMessage() != null ? c.getMessage() : L.t("stroom {0}: geen antwoord", e.getKey()));
            }
        }
        if (failed.size() == STATION_CODES.length) {
            String m = failed.get(STATION_CODES[0]);
            throw new Rws.RwsException(m != null ? m : L.t("geen stroomverwachting"));
        }
        for (String code : STATION_CODES) {
            if (d.current.containsKey(code)) continue;
            String name = STATION_NAMES.get(code);
            long[] saved = new long[1];
            Series c = loadSeries(code, saved);
            if (c != null && c.last() >= now + 24 * 3600) {
                d.current.put(code, c);
                d.notes.add(L.t("Stroom {0}: RWS gaf geen antwoord, verwachting van {1} gebruikt.", name, dayClock(saved[0])));
            } else {
                String sub = SUBSTITUTE.get(code);
                if (sub != null && d.current.containsKey(sub)) {
                    d.current.put(code, d.current.get(sub));
                    d.notes.add(L.t("Stroom {0}: RWS gaf geen antwoord, geschat met {1}.", name, STATION_NAMES.get(sub)));
                }
            }
        }
        try {
            d.level = level.get();
        } catch (Exception e) {
            d.level = new Series();
        }
        try {
            d.wind = wind();
        } catch (Exception e) {
            d.wind = new Wind();  // wind is handig maar niet nodig
        }
        return d;
    }

    /** Eén stroompunt, met twee nieuwe pogingen bij een fout. Een goede reeks wordt bewaard als reserve. */
    static Series currentWithRetry(String code, long now) throws IOException {
        IOException last = new Rws.RwsException(L.t("stroom {0}: geen antwoord", code));
        for (int attempt = 0; attempt < 3; ++attempt) {
            if (attempt > 0) {
                try {
                    Thread.sleep(attempt * 800L);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                    break;
                }
            }
            try {
                Series s = current(code, now);
                saveSeries(code, s, now);
                return s;
            } catch (IOException e) {
                last = e;
            }
        }
        throw last;
    }

    private static String isoZ(long t) {
        return WaterData.formatIsoTime(t).replace(".000+00:00", "Z");
    }

    private static String get(String url, String name) throws IOException {
        HttpURLConnection con = (HttpURLConnection) new URL(url).openConnection();
        con.setConnectTimeout(20000);
        con.setReadTimeout(30000);
        con.setUseCaches(false);
        con.setRequestProperty("Accept", "application/json");
        int status = con.getResponseCode();
        if (status != 200) throw new Rws.RwsException(name + ": HTTP " + status);
        try (InputStream in = con.getInputStream()) {
            return Rws.readAll(in, con.getContentLength(), name);
        }
    }

    private static String q(String s) {
        try {
            return URLEncoder.encode(s, "UTF-8");
        } catch (java.io.UnsupportedEncodingException e) {
            return s;
        }
    }

    /** Stroomverwachting van één RWSOS-meetpunt, in m/s. */
    static Series current(String code, long now) throws IOException {
        String url = RWSOS + "?observationTypeId=SV&sourceName=h_6&locationCode=" + q(code)
                + "&startTime=" + q(isoZ(now - 3600)) + "&endTime=" + q(isoZ(now + 6 * 86400L));
        String body = get(url, "stroom " + code);
        List<long[]> pairs = new ArrayList<>();
        List<Double> vals = new ArrayList<>();
        try {
            JSONArray results = new JSONObject(body).optJSONArray("results");
            if (results == null) throw new Rws.RwsException(L.t("stroom {0}: onleesbaar antwoord", code));
            // Niet alleen het eerste resultaat: soms staat er een leeg resultaat voor
            for (int r = 0; r < results.length(); ++r) {
                JSONArray ev = results.getJSONObject(r).optJSONArray("events");
                if (ev == null) continue;
                for (int i = 0; i < ev.length(); ++i) {
                    JSONObject e = ev.getJSONObject(i);
                    long t = WaterData.parseIsoTime(e.optString("timeStamp", ""));
                    if (t == Long.MIN_VALUE || !e.has("value") || e.isNull("value")) continue;
                    double v;
                    try {
                        v = Double.parseDouble(e.get("value").toString());
                    } catch (NumberFormatException x) {
                        continue;
                    }
                    if (Double.isNaN(v) || Double.isInfinite(v) || Math.abs(v) >= 10) continue;
                    pairs.add(new long[] {t, vals.size()});
                    vals.add(v);
                }
            }
        } catch (JSONException e) {
            throw new Rws.RwsException(L.t("stroom {0}: onleesbaar antwoord", code));
        }
        Collections.sort(pairs, new Comparator<long[]>() {
            @Override
            public int compare(long[] a, long[] b) {
                return Long.compare(a[0], b[0]);
            }
        });
        Series s = new Series();
        for (long[] p : pairs) {
            if (!s.isEmpty() && s.last() == p[0]) continue;
            s.t.add(p[0]);
            s.v.add(vals.get((int) p[1]));
        }
        if (s.isEmpty()) throw new Rws.RwsException(L.t("stroom {0}: geen verwachting", code));
        return s;
    }

    /** Verwachte waterstand Dordrecht in m NAP. */
    static Series level(long now) throws IOException, JSONException {
        String body = Rws.post(Rws.requestBody(LEVEL_STATION, WaterData.VERWACHTING, now - 3600, now + 4 * 86400L),
                "waterstand");
        Series s = new Series();
        if (body == null) return s;
        JSONArray lijst = new JSONObject(body).optJSONArray("WaarnemingenLijst");
        if (lijst == null) return s;
        List<double[]> pairs = new ArrayList<>();
        for (int w = 0; w < lijst.length(); ++w) {
            JSONArray m = lijst.getJSONObject(w).optJSONArray("MetingenLijst");
            if (m == null) continue;
            for (int i = 0; i < m.length(); ++i) {
                JSONObject o = m.getJSONObject(i);
                JSONObject mw = o.optJSONObject("Meetwaarde");
                if (mw == null || !mw.has("Waarde_Numeriek") || mw.isNull("Waarde_Numeriek")) continue;
                long t = WaterData.parseIsoTime(o.optString("Tijdstip", ""));
                double v = mw.getDouble("Waarde_Numeriek");
                if (t == Long.MIN_VALUE || v >= 9000) continue;
                pairs.add(new double[] {t, v / 100});
            }
        }
        Collections.sort(pairs, new Comparator<double[]>() {
            @Override
            public int compare(double[] a, double[] b) {
                return Double.compare(a[0], b[0]);
            }
        });
        for (double[] p : pairs) {
            s.t.add((long) p[0]);
            s.v.add(p[1]);
        }
        return s;
    }

    /** Windverwachting per uur (Open-Meteo, beste model voor de plek; in Nederland o.a. KNMI). */
    static Wind wind() throws IOException, JSONException {
        String url = "https://api.open-meteo.com/v1/forecast?latitude=" + LAT + "&longitude=" + LON
                + "&hourly=wind_speed_10m,wind_direction_10m,wind_gusts_10m&wind_speed_unit=ms&timeformat=unixtime"
                + "&past_hours=2&forecast_days=6";
        JSONObject h = new JSONObject(get(url, "wind")).getJSONObject("hourly");
        JSONArray time = h.getJSONArray("time"), sp = h.getJSONArray("wind_speed_10m"),
                dir = h.getJSONArray("wind_direction_10m"), gu = h.getJSONArray("wind_gusts_10m");
        Wind w = new Wind();
        for (int i = 0; i < time.length() && i < sp.length() && i < dir.length() && i < gu.length(); ++i) {
            if (sp.isNull(i) || dir.isNull(i)) continue;
            double s = sp.getDouble(i);
            w.t.add(time.getLong(i));
            w.speed.add(s);
            w.dirFrom.add(dir.getDouble(i));
            w.gust.add(gu.isNull(i) ? s : gu.getDouble(i));
        }
        return w;
    }

    // ---- Reserve: laatste goede stroomverwachting per punt ------------------------------------

    private static File seriesFile(String code) {
        return cacheDir != null ? new File(cacheDir, "vaarplanner-stroom-" + code + ".json") : null;
    }

    static void saveSeries(String code, Series s, long now) {
        File f = seriesFile(code);
        if (f == null) return;
        try {
            JSONObject o = new JSONObject().put("savedAt", now).put("t", new JSONArray(s.t)).put("v", new JSONArray(s.v));
            File tmp = new File(f.getPath() + ".tmp");
            try (FileOutputStream out = new FileOutputStream(tmp)) {
                out.write(o.toString().getBytes(StandardCharsets.UTF_8));
            }
            if (!tmp.renameTo(f)) tmp.delete();
        } catch (IOException | JSONException ignored) {
            // geen reserve
        }
    }

    static Series loadSeries(String code, long[] savedAt) {
        File f = seriesFile(code);
        if (f == null || !f.isFile()) return null;
        try (FileInputStream in = new FileInputStream(f)) {
            JSONObject o = new JSONObject(Rws.readAll(in, (int) f.length(), "reserve"));
            JSONArray t = o.getJSONArray("t"), v = o.getJSONArray("v");
            if (t.length() != v.length() || t.length() == 0) return null;
            Series s = new Series();
            for (int i = 0; i < t.length(); ++i) {
                s.t.add(t.getLong(i));
                s.v.add(v.getDouble(i));
            }
            savedAt[0] = o.getLong("savedAt");
            return s;
        } catch (IOException | JSONException e) {
            return null;
        }
    }

    // ---- Opmaak -----------------------------------------------------------------------------------

    static String dayClock(long t) {
        Calendar c = Calendar.getInstance();
        c.setTimeInMillis(t * 1000L);
        return Format.days()[c.get(Calendar.DAY_OF_WEEK) - 1] + " " + Format.clock(t);
    }

    static String duration(int m) {
        return m >= 60 ? L.t("{0} u {1}", m / 60, String.format(Locale.ROOT, "%02d", m % 60)) : m + " min";
    }

    static String shortDuration(int m) {
        return m % 60 == 0 ? L.t("{0}u", m / 60) : (m / 60) + ":" + String.format(Locale.ROOT, "%02d", m % 60);
    }

    static String dec(double v) {
        String s;
        if (v == Math.rint(v)) s = String.format(Locale.ROOT, "%.0f", v);
        else if (Math.abs(v * 10 - Math.rint(v * 10)) < 0.001) s = String.format(Locale.ROOT, "%.1f", v);
        else s = String.format(Locale.ROOT, "%.2f", v);
        return s.replace('.', L.komma());
    }

    static final double KMH_PER_KNOT = 1.852;

    /** "2,2 km/u mee" of "1,2 kn tegen". */
    static String current(double along, boolean knots) {
        if (Double.isNaN(along)) return L.t("stroom onbekend");
        double v = Math.abs(along) * (knots ? 3.6 / KMH_PER_KNOT : 3.6);
        if (v < 0.1) return L.t("geen stroom");
        return dec1(v) + " " + (knots ? "kn" : L.t("km/u")) + " " + (along >= 0 ? L.t("mee") : L.t("tegen"));
    }

    /** De beoordeling als woord, zodat hij niet alleen uit de kleur blijkt. */
    static String woord(int rating) {
        return rating == GOOD ? L.t("goed") : rating == FAIR ? L.t("matig") : L.t("afraden");
    }

    static int color(int rating) {
        return rating == GOOD ? Theme.UP : rating == FAIR ? Theme.WARN : Theme.ERR;
    }
}
