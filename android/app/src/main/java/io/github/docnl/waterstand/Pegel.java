package io.github.docnl.waterstand;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.zip.GZIPInputStream;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Duitse meetpunten via PEGELONLINE van de Wasserstraßen- und Schifffahrtsverwaltung des Bundes
 * (WSV). Open data onder de licentie DL-DE Zero 2.0, zonder account of sleutel.
 *
 * <ul>
 * <li>Waterstand (W): stand op de peilschaal in cm, elke 15 minuten (aan de kust elke minuut).</li>
 * <li>Verwachting (WV): bij ruim 40 meetpunten aan Rijn, Elbe, Oder en Donau.</li>
 * <li>Astronomisch getij en kustverwachting komen van het BSH ({@link Bsh}).</li>
 * </ul>
 *
 * De lijst met meetpunten wordt alleen opgehaald als Duitsland aan staat, en daarna hooguit
 * eens per week ververst. Zelfde opzet als Pegel.swift in de iOS-app.
 */
public final class Pegel {
    static final String BASE = "https://www.pegelonline.wsv.de/webservices/rest-api/v2/";
    public static final String INFO_URL = "https://www.pegelonline.wsv.de/webservice/ueberblick";
    public static final String PREFIX = "de.";
    static final long LIST_MAX_AGE_MS = 7L * 86400 * 1000;

    /** Meetpunten van deze WSV-diensten liggen aan zee of in getijwater. */
    static final Set<String> KUST = new HashSet<>(Arrays.asList(
            "STANDORT TÖNNING", "STANDORT CUXHAVEN", "STANDORT EMDEN", "WILHELMSHAVEN", "BREMERHAVEN",
            "BREMEN", "STANDORT HAMBURG", "HAMBURG PORT AUTHORITY", "STANDORT BRUNSBÜTTEL",
            "STANDORT STRALSUND", "STANDORT LÜBECK", "STANDORT KIEL"));
    /** Niet van de WSV zelf of buiten Duitsland: Nederlandse punten staan al bij Rijkswaterstaat. */
    static final Set<String> OVERSLAAN = new HashSet<>(Arrays.asList(
            "RIJKSWATERSTAAT", "BUNDESAMT FÜR UMWELT CH", "VIA DONAU"));

    private Pegel() {}

    /** Bestand voor de bewaarde lijst; door de app gezet (filesDir). Null = niet bewaren. */
    public static volatile File file;
    private static volatile Stations.Station[] stations;

    /** Bewaarde lijst (leeg tot de eerste keer ophalen). */
    public static Stations.Station[] stations() {
        Stations.Station[] s = stations;
        if (s == null) {
            s = loadSaved();
            stations = s;
        }
        return s;
    }

    public static boolean needsRefresh() {
        File f = file;
        if (stations().length == 0 || f == null || !f.exists()) return true;
        return System.currentTimeMillis() - f.lastModified() > LIST_MAX_AGE_MS;
    }

    /** Eigen compact formaat: [nummer, naam, lat, lon, vlaggen, water]. */
    private static Stations.Station[] loadSaved() {
        File f = file;
        if (f == null || !f.exists()) return new Stations.Station[0];
        try (InputStream in = new FileInputStream(f)) {
            JSONArray rows = new JSONArray(readAll(in));
            List<Stations.Station> l = new ArrayList<>();
            for (int i = 0; i < rows.length(); i++) {
                JSONArray r = rows.getJSONArray(i);
                String nr = r.getString(0), water = r.optString(5, "");
                l.add(new Stations.Station(PREFIX + nr, r.getString(1), r.getDouble(2), r.getDouble(3),
                        r.getInt(4) | Bsh.flags(nr), Stations.DE, water.isEmpty() ? null : water));
            }
            return l.toArray(new Stations.Station[0]);
        } catch (IOException | JSONException e) {
            return new Stations.Station[0];
        }
    }

    /** Haalt de lijst van PEGELONLINE: alle meetpunten met W, en welke ook WV hebben. */
    public static int refreshStations() throws IOException {
        try {
            JSONArray lijst = new JSONArray(get(BASE + "stations.json?timeseries=W", false));
            Set<String> wv = new HashSet<>();
            try {
                JSONArray v = new JSONArray(get(BASE + "stations.json?timeseries=WV", false));
                for (int i = 0; i < v.length(); i++) wv.add(v.getJSONObject(i).optString("number"));
            } catch (IOException | JSONException e) {
                // zonder verwachtingen verder
            }
            JSONArray rows = new JSONArray();
            List<Stations.Station> list = new ArrayList<>();
            for (int i = 0; i < lijst.length(); i++) {
                JSONObject s = lijst.getJSONObject(i);
                String nr = s.optString("number", "");
                if (nr.isEmpty() || !nr.matches("[0-9]+") || !s.has("latitude") || !s.has("longitude")) continue;
                String dienst = s.optString("agency", "");
                if (OVERSLAAN.contains(dienst)) continue;
                String naam = mooi(s.optString("longname", s.optString("shortname", nr)));
                JSONObject w = s.optJSONObject("water");
                String water = w != null ? mooi(w.optString("longname", "")) : "";
                int flags = 0;
                if (wv.contains(nr)) flags |= Stations.V;
                if (KUST.contains(dienst)) flags |= Stations.K;
                double lat = s.getDouble("latitude"), lon = s.getDouble("longitude");
                rows.put(new JSONArray().put(nr).put(naam).put(lat).put(lon).put(flags).put(water));
                list.add(new Stations.Station(PREFIX + nr, naam, lat, lon, flags | Bsh.flags(nr), Stations.DE,
                        water.isEmpty() ? null : water));
            }
            if (list.size() < 100) throw new Rws.RwsException("PEGELONLINE: " + L.t("maar {0} meetpunten", list.size()));
            File f = file;
            if (f != null) {
                try (FileOutputStream out = new FileOutputStream(f)) {
                    out.write(rows.toString().getBytes(StandardCharsets.UTF_8));
                }
            }
            stations = list.toArray(new Stations.Station[0]);
            return list.size();
        } catch (JSONException e) {
            throw new Rws.RwsException("PEGELONLINE: " + L.t("onleesbare lijst"));
        }
    }

    /** "DUISBURG-RUHRORT" -> "Duisburg-Ruhrort", "HAMM UW" -> "Hamm UW". */
    static String mooi(String s) {
        Set<String> afk = new HashSet<>(Arrays.asList("OP", "UP", "OW", "UW", "AP", "BP", "MPM", "DFH", "ABZ",
                "BHV", "WHV", "SHW", "ESK", "AK", "UF", "LT", "II", "III", "HW", "NW", "NOK", "MLK"));
        StringBuilder out = new StringBuilder(), word = new StringBuilder();
        String in = s.replace('_', ' ');
        for (int i = 0; i <= in.length(); i++) {
            char ch = i < in.length() ? in.charAt(i) : ' ';
            if (i < in.length() && Character.isLetterOrDigit(ch)) {
                word.append(ch);
                continue;
            }
            String w = word.toString();
            if (afk.contains(w) || w.length() <= 1) out.append(w);
            else out.append(w.charAt(0)).append(w.substring(1).toLowerCase(Locale.GERMAN));
            word.setLength(0);
            if (i < in.length()) out.append(ch);
        }
        return out.toString();
    }

    static String number(String code) {
        return code.startsWith(PREFIX) ? code.substring(PREFIX.length()) : code;
    }

    /** Meting (48 uur terug), verwachting en (aan de kust) getij van het BSH. */
    public static WaterData fetchAll(String code, long now) throws IOException {
        WaterData d = new WaterData(now);
        String nr = number(code);
        String span = "start=" + isoQuery(d.gridStart) + "&end=" + isoQuery(d.gridEnd());
        Stations.Station st = Stations.find(code);
        Bsh.Item item = Bsh.item(nr);
        boolean wv = st != null && st.has(Stations.V) && (item == null || !item.verwachting);
        resample(points(get(BASE + "stations/" + nr + "/W/measurements.json?" + span, false)),
                WaterData.METING, d, 3600);
        boolean hasV = false;
        if (wv) {
            try {
                String v = get(BASE + "stations/" + nr + "/WV/measurements.json?" + span, true);
                if (v != null) {
                    resample(points(v), WaterData.VERWACHTING, d, 3 * 3600);
                    hasV = true;
                }
            } catch (IOException e) {
                // zonder verwachting verder
            }
        }
        try {
            Bsh.Curve c = Bsh.curve(nr);
            if (c != null) {
                resample(c.getij, WaterData.ASTRONOMISCH, d, 3600);
                if (!hasV) resample(c.verwachting, WaterData.VERWACHTING, d, 3600);
            }
        } catch (IOException e) {
            // zonder getij verder
        }
        d.valid = true;
        return d;
    }

    /** Tijden en waarden uit [{timestamp, value}], op volgorde. */
    static List<long[]> points(String json) throws IOException {
        List<long[]> r = new ArrayList<>();
        try {
            JSONArray arr = new JSONArray(json);
            for (int i = 0; i < arr.length(); i++) {
                JSONObject p = arr.getJSONObject(i);
                long t = WaterData.parseIsoTime(p.optString("timestamp", ""));
                if (t == Long.MIN_VALUE || !p.has("value") || p.isNull("value")) continue;
                r.add(new long[] {t, Double.doubleToLongBits(p.getDouble("value"))});
            }
        } catch (JSONException e) {
            throw new Rws.RwsException("PEGELONLINE: " + L.t("onleesbaar antwoord"));
        }
        sort(r);
        return r;
    }

    static void sort(List<long[]> r) {
        java.util.Collections.sort(r, new java.util.Comparator<long[]>() {
            @Override
            public int compare(long[] a, long[] b) {
                return Long.compare(a[0], b[0]);
            }
        });
    }

    /**
     * Zet een reeks met eigen tijdstappen op het raster van 10 minuten: op elk slot de lineair
     * geïnterpoleerde waarde, behalve over gaten groter dan maxGap. Punten: {tijd, doubleToLongBits(waarde)}.
     */
    static void resample(List<long[]> pts, int series, WaterData d, long maxGap) {
        if (pts.isEmpty()) return;
        long first = pts.get(0)[0];
        long[] last = pts.get(pts.size() - 1);
        int j = 0;
        for (int slot = 0; slot < WaterData.GRID_SLOTS; slot++) {
            long t = d.timeOf(slot);
            if (t < first) continue;
            if (t > last[0]) break;
            while (j + 1 < pts.size() && pts.get(j + 1)[0] <= t) j++;
            long t1 = pts.get(j)[0];
            double v1 = Double.longBitsToDouble(pts.get(j)[1]);
            if (t1 == t) {
                d.put(series, t, v1);
                continue;
            }
            if (j + 1 >= pts.size()) break;
            long t2 = pts.get(j + 1)[0];
            double v2 = Double.longBitsToDouble(pts.get(j + 1)[1]);
            if (t2 - t1 > maxGap) continue;
            d.put(series, t, v1 + (v2 - v1) * (t - t1) / (double) (t2 - t1));
        }
        if (series == WaterData.METING) d.put(series, last[0], Double.longBitsToDouble(last[1]));
    }

    /** "2026-12-08T21:40:00.000Z": zo nemen PEGELONLINE en het HIC het in de adresregel aan. */
    static String isoQuery(long t) {
        return WaterData.formatIsoTime(t).substring(0, 23) + "Z";
    }

    /** GET; met missingOK geeft HTTP 404 null. */
    static String get(String url, boolean missingOK) throws IOException {
        HttpURLConnection con = (HttpURLConnection) new URL(url).openConnection();
        con.setConnectTimeout(20000);
        con.setReadTimeout(30000);
        con.setRequestProperty("Accept", "application/json");
        con.setRequestProperty("Accept-Encoding", "gzip");
        String host = con.getURL().getHost();
        String naam = host.contains("pegelonline") ? "PEGELONLINE" : host.contains("bsh") ? "BSH" : "HIC";
        int status = con.getResponseCode();
        if (status == 404 && missingOK) return null;
        if (status != 200) throw new Rws.RwsException(naam + ": HTTP " + status);
        InputStream in = con.getInputStream();
        if ("gzip".equalsIgnoreCase(con.getContentEncoding())) in = new GZIPInputStream(in);
        try {
            return readAll(in);
        } finally {
            in.close();
        }
    }

    static String readAll(InputStream in) throws IOException {
        ByteArrayOutputStream buf = new ByteArrayOutputStream();
        byte[] b = new byte[16384];
        int n;
        while ((n = in.read(b)) > 0) {
            buf.write(b, 0, n);
            if (buf.size() > 8 * 1024 * 1024) throw new Rws.RwsException(L.t("antwoord te groot"));
        }
        return new String(buf.toByteArray(), StandardCharsets.UTF_8);
    }
}
