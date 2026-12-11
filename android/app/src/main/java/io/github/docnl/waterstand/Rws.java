package io.github.docnl.waterstand;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Ophalen bij de openbare Waterwebservices van Rijkswaterstaat (geen account of sleutel nodig).
 * Drie aanvragen per verversing: meting, verwachting en astronomisch getij, 24 uur terug tot
 * 24 uur vooruit. Zelfde aanpak als src/rws.cpp van de firmware.
 */
public final class Rws {
    private static final String URL_WAARNEMINGEN =
            "https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen";
    static final String[] PROCES_TYPE = {"meting", "verwachting", "astronomisch"};

    private Rws() {}

    /** Fout met een melding die op het scherm kan (bijvoorbeeld "meting: HTTP 500"). */
    public static final class RwsException extends IOException {
        RwsException(String msg) {
            super(msg);
        }
    }

    /** Haalt alle drie de reeksen op. Gooit een IOException met een Nederlandse melding bij een fout. */
    public static WaterData fetchAll(String stationCode, long now) throws IOException {
        WaterData d = new WaterData(now);
        fetchSeries(stationCode, WaterData.METING, d.gridStart, now, d);
        fetchSeries(stationCode, WaterData.VERWACHTING, d.gridStart, d.gridEnd(), d);
        fetchSeries(stationCode, WaterData.ASTRONOMISCH, d.gridStart, d.gridEnd(), d);
        d.valid = true;
        return d;
    }

    /** Meetpunt verder dan dit telt niet als vervanger voor een ontbrekende reeks. */
    static final double FALLBACK_KM = 15;

    /** Resultaat van {@link #fetchWithFallback}: het gebruikte meetpunt en de gegevens. */
    public static final class Result {
        public final Stations.Station station;
        public final WaterData data;

        Result(Stations.Station station, WaterData data) {
            this.station = station;
            this.data = data;
        }
    }

    /**
     * Haalt de gegevens van een meetpunt op en vangt ontbrekende reeksen op. Rijkswaterstaat
     * levert niet altijd alle drie (bijvoorbeeld geen astronomisch getij bij IJmuiden,
     * noordersluis, west). Bij automatische keuze zonder metingen wordt het volgende meetpunt
     * in de buurt geprobeerd; ontbreekt alleen het astronomisch getij, dan komt dat van het
     * dichtstbijzijnde meetpunt binnen {@value #FALLBACK_KM} km dat het wel heeft.
     */
    public static Result fetchWithFallback(Stations.Station st, boolean auto, double lat, double lon, long now)
            throws IOException {
        if (Stations.DE.equals(st.land)) return new Result(st, Pegel.fetchAll(st.code, now));
        if (Stations.BE.equals(st.land)) return new Result(st, Hic.fetchAll(st.code, now));
        WaterData d = fetchAll(st.code, now);
        if (auto && !d.hasSeries(WaterData.METING) && !Double.isNaN(lat)) {
            int tries = 0;
            for (Stations.Station other : Stations.byDistance(lat, lon)) {
                if (other == st || !other.full() || !other.isNl() || tries >= 3) continue;
                if (Stations.distanceKm(lat, lon, other) > Stations.distanceKm(lat, lon, st) + FALLBACK_KM) break;
                tries++;
                WaterData o = fetchAll(other.code, now);
                if (o.hasSeries(WaterData.METING)) {
                    st = other;
                    d = o;
                    break;
                }
            }
        }
        if (!d.hasSeries(WaterData.ASTRONOMISCH) && st.has(Stations.T)) {
            for (Stations.Station other : Stations.byDistance(st.lat, st.lon)) {
                if (other == st || !other.has(Stations.A) || !other.isNl()
                        || other.has(Stations.M) != st.has(Stations.M)) continue;  // geen NAP en MSL door elkaar
                if (Stations.distanceKm(st.lat, st.lon, other) > FALLBACK_KM) break;
                fetchSeries(other.code, WaterData.ASTRONOMISCH, d.gridStart, d.gridEnd(), d);
                if (d.hasSeries(WaterData.ASTRONOMISCH)) {
                    d.astroFrom = other;
                    break;
                }
            }
        }
        return new Result(st, d);
    }

    /** NAP, of MSL voor de platforms op de Noordzee. */
    static String hoedanigheid(String code) {
        Stations.Station s = Stations.find(code);
        return s != null ? s.hoedanigheid() : "NAP";
    }

    static String requestBody(String code, int series, long from, long to) throws JSONException {
        JSONObject aquo = new JSONObject()
                .put("Compartiment", new JSONObject().put("Code", "OW"))
                .put("Grootheid", new JSONObject().put("Code", "WATHTE"))
                .put("Hoedanigheid", new JSONObject().put("Code", hoedanigheid(code)))
                .put("ProcesType", PROCES_TYPE[series]);
        return new JSONObject()
                .put("Locatie", new JSONObject().put("Code", code))
                .put("AquoPlusWaarnemingMetadata", new JSONObject().put("AquoMetadata", aquo))
                .put("Periode", new JSONObject()
                        .put("Begindatumtijd", WaterData.formatIsoTime(from))
                        .put("Einddatumtijd", WaterData.formatIsoTime(to)))
                .toString();
    }

    private static void fetchSeries(String code, int series, long from, long to, WaterData out)
            throws IOException {
        String name = PROCES_TYPE[series];
        HttpURLConnection con = null;
        try {
            byte[] body = requestBody(code, series, from, to).getBytes(StandardCharsets.UTF_8);
            con = (HttpURLConnection) new URL(URL_WAARNEMINGEN).openConnection();
            con.setConnectTimeout(20000);
            con.setReadTimeout(30000);
            con.setRequestMethod("POST");
            con.setDoOutput(true);
            con.setRequestProperty("Content-Type", "application/json");
            con.setRequestProperty("Accept", "application/json");
            con.setFixedLengthStreamingMode(body.length);
            try (OutputStream os = con.getOutputStream()) {
                os.write(body);
            }
            int status = con.getResponseCode();
            if (status == 204) return;  // geen gegevens in deze periode
            if (status != 200) throw new RwsException(name + ": HTTP " + status);
            String payload;
            try (InputStream in = con.getInputStream()) {
                payload = readAll(in);
            }
            storeMeasurements(payload, series, out);
        } catch (JSONException e) {
            throw new RwsException(name + ": onleesbaar antwoord");
        } finally {
            if (con != null) con.disconnect();
        }
    }

    /** Zet alle metingen uit een JSON-antwoord in het raster. Geeft het aantal geplaatste waarden. */
    static int storeMeasurements(String payload, int series, WaterData out) throws JSONException {
        JSONObject doc = new JSONObject(payload);
        JSONArray lijst = doc.optJSONArray("WaarnemingenLijst");
        if (lijst == null) return 0;
        int count = 0;
        for (int w = 0; w < lijst.length(); ++w) {
            JSONArray metingen = lijst.getJSONObject(w).optJSONArray("MetingenLijst");
            if (metingen == null) continue;
            for (int i = 0; i < metingen.length(); ++i) {
                JSONObject m = metingen.getJSONObject(i);
                JSONObject mw = m.optJSONObject("Meetwaarde");
                if (mw == null || !mw.has("Waarde_Numeriek") || mw.isNull("Waarde_Numeriek")) continue;
                long t = WaterData.parseIsoTime(m.optString("Tijdstip", ""));
                if (t == Long.MIN_VALUE) continue;
                if (out.put(series, t, mw.getDouble("Waarde_Numeriek"))) ++count;
            }
        }
        return count;
    }

    private static String readAll(InputStream in) throws IOException {
        ByteArrayOutputStream buf = new ByteArrayOutputStream();
        byte[] b = new byte[16384];
        int n;
        while ((n = in.read(b)) > 0) buf.write(b, 0, n);
        return new String(buf.toByteArray(), StandardCharsets.UTF_8);
    }
}
