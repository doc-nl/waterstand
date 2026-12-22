package io.github.docnl.waterstand;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.ThreadFactory;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Ophalen bij de openbare Waterwebservices van Rijkswaterstaat (geen account of sleutel nodig).
 * Meting, verwachting en astronomisch getij, 48 uur terug tot 48 uur vooruit. De eerste keer in
 * één verzoek zonder ProcesType: Rijkswaterstaat geeft dan alle drie de reeksen terug, apart per
 * ProcesType. Bij verversen wordt alleen het nieuwe stuk opgehaald, per reeks en tegelijk
 * (zie {@link #update}). Zelfde aanpak als Rws.swift van de iOS-app.
 */
public final class Rws {
    private static final String URL_WAARNEMINGEN =
            "https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen";
    static final String[] PROCES_TYPE = {"meting", "verwachting", "astronomisch"};
    /** Reeksnummer voor een verzoek zonder ProcesType: alle drie de reeksen in één antwoord. */
    static final int ALL_SERIES = -1;
    /** Groter antwoord dan dit wordt geweigerd (normaal 80 tot 420 kB). */
    static final int MAX_RESPONSE_BYTES = 4 * 1024 * 1024;

    static String seriesName(int series) {
        return series >= 0 && series < PROCES_TYPE.length ? PROCES_TYPE[series] : "waterstand";
    }

    private Rws() {}

    /** Fout met een melding die op het scherm kan (bijvoorbeeld "meting: HTTP 500"). */
    public static final class RwsException extends IOException {
        RwsException(String msg) {
            super(msg);
        }
    }

    /**
     * Verzoeken tegelijk: de server antwoordt per reeks in 0,1 tot 0,7 s, dus parallel is de
     * wachttijd die van het traagste verzoek in plaats van de som. Daemon-threads, zodat ze het
     * afsluiten van de app (of de tests) niet ophouden.
     */
    static final ExecutorService POOL = Executors.newFixedThreadPool(4, new ThreadFactory() {
        @Override
        public Thread newThread(Runnable r) {
            Thread t = new Thread(r, "rws");
            t.setDaemon(true);
            return t;
        }
    });

    /** Een op te halen stuk van een reeks: meetpunt, reeks en periode. */
    static final class Part {
        final String code;
        final int series;
        final long from, to;

        Part(String code, int series, long from, long to) {
            this.code = code;
            this.series = series;
            this.from = from;
            this.to = to;
        }
    }

    /**
     * Haalt de stukken tegelijk op en zet ze daarna (op deze thread, op volgorde) in het raster.
     * Gooit de eerste fout, met een Nederlandse melding.
     */
    static void fetchParts(final Part[] parts, WaterData out) throws IOException {
        @SuppressWarnings("unchecked")
        Future<String>[] f = new Future[parts.length];
        for (int i = 0; i < parts.length; ++i) {
            final Part p = parts[i];
            f[i] = POOL.submit(new Callable<String>() {
                @Override
                public String call() throws IOException {
                    String body;
                    try {
                        body = requestBody(p.code, p.series, p.from, p.to);
                    } catch (JSONException e) {
                        throw new RwsException(seriesName(p.series) + ": " + L.t("aanvraag mislukt"));
                    }
                    return post(body, seriesName(p.series));
                }
            });
        }
        try {
            for (int i = 0; i < parts.length; ++i) {
                String payload;
                try {
                    payload = f[i].get();
                } catch (ExecutionException e) {
                    Throwable c = e.getCause();
                    if (c instanceof IOException) throw (IOException) c;
                    throw new IOException(c);
                }
                if (payload == null) continue;  // geen gegevens in deze periode
                try {
                    storeMeasurements(payload, parts[i].series, out);
                } catch (JSONException e) {
                    throw new RwsException(seriesName(parts[i].series) + ": " + L.t("onleesbaar antwoord"));
                }
            }
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new java.io.InterruptedIOException("afgebroken");
        } finally {
            for (Future<String> x : f) x.cancel(true);
        }
    }

    /** Haalt alle drie de reeksen op, in één verzoek. De meting loopt vanzelf tot nu. */
    public static WaterData fetchAll(String stationCode, long now) throws IOException {
        WaterData d = new WaterData(now);
        fetchParts(new Part[] {new Part(stationCode, ALL_SERIES, d.gridStart, d.gridEnd())}, d);
        d.valid = true;
        d.fullFetchAt = now;
        return d;
    }

    /** Na zoveel tijd wordt bij verversen weer alles opgehaald in plaats van alleen het nieuwe stuk. */
    static final long FULL_REFRESH_SECONDS = 3 * 3600;
    /** De verwachting wordt bij verversen vanaf zoveel terug opnieuw opgehaald (die wordt bijgesteld). */
    static final long FORECAST_OVERLAP_SECONDS = 3 * 3600;
    /** De meting vanaf zoveel voor de laatste meting (late of gecorrigeerde waarden). */
    static final long MEASUREMENT_OVERLAP_SECONDS = 3600;

    /** Of {@link #update} kan in plaats van een volledige {@link #fetchAll}. */
    public static boolean canUpdate(WaterData prev, long now) {
        return prev != null && prev.valid && prev.fullFetchAt > 0 && now >= prev.fullFetchAt
                && now - prev.fullFetchAt < FULL_REFRESH_SECONDS && prev.hasSeries(WaterData.METING);
    }

    /** De stukken die {@link #update} ophaalt. Apart, zodat het zonder netwerk te testen is. */
    static Part[] updateParts(String code, WaterData prev, WaterData d, long now) {
        List<Part> parts = new ArrayList<>(3);
        long mFrom = Math.max(d.gridStart, prev.lastMeasurementTime - MEASUREMENT_OVERLAP_SECONDS);
        parts.add(new Part(code, WaterData.METING, mFrom, now));
        long vFrom = prev.hasSeries(WaterData.VERWACHTING)
                ? Math.max(d.gridStart, now - FORECAST_OVERLAP_SECONDS) : d.gridStart;
        parts.add(new Part(code, WaterData.VERWACHTING, vFrom, d.gridEnd()));
        if (prev.hasSeries(WaterData.ASTRONOMISCH)) {
            // Astronomisch getij verandert nooit: alleen het stuk dat er aan het eind bij komt
            long aFrom = Math.max(d.gridStart, prev.gridEnd());
            if (aFrom < d.gridEnd()) {
                parts.add(new Part(prev.astroFrom != null ? prev.astroFrom.code : code,
                        WaterData.ASTRONOMISCH, aFrom, d.gridEnd()));
            }
        }
        return parts.toArray(new Part[0]);
    }

    /**
     * Ververst alleen wat nieuw is: meting vanaf een uur voor de laatste meting, verwachting vanaf
     * drie uur terug en van het astronomisch getij alleen het stuk dat er aan het eind bij komt.
     * Wat al bekend was schuift mee naar het nieuwe raster. Duitse en Belgische meetpunten: kleine
     * antwoorden, gewoon alles opnieuw.
     */
    public static WaterData update(Stations.Station st, WaterData prev, long now) throws IOException {
        if (Stations.DE.equals(st.land)) return behoud(prev, Pegel.fetchAll(st.code, now), now);
        if (Stations.BE.equals(st.land)) return behoud(prev, Hic.fetchAll(st.code, now), now);
        WaterData d = WaterData.rebase(prev, now);
        fetchParts(updateParts(st.code, prev, d, now), d);
        d.valid = true;
        return d;
    }

    /** Na een antwoord waarin een reeks ontbrak die we wel hadden, wordt na zoveel tijd weer alles opgehaald. */
    static final long RETRY_FULL_SECONDS = 15 * 60;

    /** Houdt reeksen die in een volledig antwoord helemaal ontbreken (storing bij de bron) uit prev. */
    static WaterData behoud(WaterData prev, WaterData d, long now) {
        if (d.vulAan(prev) && d.fullFetchAt > 0) d.fullFetchAt = now - FULL_REFRESH_SECONDS + RETRY_FULL_SECONDS;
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
     * bekend = wat we van dit meetpunt al hadden (of null), voor reeksen die nu ontbreken.
     */
    public static Result fetchWithFallback(Stations.Station st, boolean auto, double lat, double lon, long now,
            WaterData bekend) throws IOException {
        final Stations.Station gevraagd = st;
        if (Stations.DE.equals(st.land)) return new Result(st, behoud(bekend, Pegel.fetchAll(st.code, now), now));
        if (Stations.BE.equals(st.land)) return new Result(st, behoud(bekend, Hic.fetchAll(st.code, now), now));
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
                fetchParts(new Part[] {new Part(other.code, WaterData.ASTRONOMISCH, d.gridStart, d.gridEnd())}, d);
                if (d.hasSeries(WaterData.ASTRONOMISCH)) {
                    d.astroFrom = other;
                    break;
                }
            }
        }
        return new Result(st, st == gevraagd ? behoud(bekend, d, now) : d);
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
                .put("Hoedanigheid", new JSONObject().put("Code", hoedanigheid(code)));
        if (series >= 0 && series < PROCES_TYPE.length) aquo.put("ProcesType", PROCES_TYPE[series]);
        return new JSONObject()
                .put("Locatie", new JSONObject().put("Code", code))
                .put("AquoPlusWaarnemingMetadata", new JSONObject().put("AquoMetadata", aquo))
                .put("Periode", new JSONObject()
                        .put("Begindatumtijd", WaterData.formatIsoTime(from))
                        .put("Einddatumtijd", WaterData.formatIsoTime(to)))
                .toString();
    }

    /**
     * Een POST naar Rijkswaterstaat; geeft het antwoord, of null bij HTTP 204 (geen gegevens).
     * De verbinding wordt niet met disconnect() gesloten: na het volledig lezen gaat hij terug in de
     * pool van HttpURLConnection, zodat het volgende verzoek geen nieuwe TLS-handdruk nodig heeft.
     * Ook gebruikt voor temperatuur en afvoer (Extra) en de stromingplanner.
     */
    static String post(String json, String name) throws IOException {
        byte[] body = json.getBytes(StandardCharsets.UTF_8);
        HttpURLConnection con = (HttpURLConnection) new URL(URL_WAARNEMINGEN).openConnection();
        con.setConnectTimeout(20000);
        con.setReadTimeout(30000);
        con.setUseCaches(false);
        con.setRequestMethod("POST");
        con.setDoOutput(true);
        con.setRequestProperty("Content-Type", "application/json");
        con.setRequestProperty("Accept", "application/json");
        con.setFixedLengthStreamingMode(body.length);
        try (OutputStream os = con.getOutputStream()) {
            os.write(body);
        }
        int status = con.getResponseCode();
        if (status == 204) {
            drain(con.getErrorStream());
            return null;
        }
        if (status != 200) {
            drain(con.getErrorStream());
            throw new RwsException(name + ": HTTP " + status);
        }
        try (InputStream in = con.getInputStream()) {
            return readAll(in, con.getContentLength(), name);
        }
    }

    /** Leest en sluit een foutantwoord, zodat de verbinding hergebruikt kan worden. */
    private static void drain(InputStream in) {
        if (in == null) return;
        try {
            byte[] b = new byte[4096];
            while (in.read(b) > 0) {
                // weggooien
            }
        } catch (IOException ignored) {
            // dan maar een nieuwe verbinding
        } finally {
            try {
                in.close();
            } catch (IOException ignored) {
                // niets aan te doen
            }
        }
    }

    /**
     * Zet alle metingen uit een JSON-antwoord in het raster. Geeft het aantal geplaatste waarden.
     * Bij {@link #ALL_SERIES} bepaalt het ProcesType van elk blok in welke reeks de waarden komen.
     */
    static int storeMeasurements(String payload, int series, WaterData out) throws JSONException {
        JSONObject doc = new JSONObject(payload);
        JSONArray lijst = doc.optJSONArray("WaarnemingenLijst");
        if (lijst == null) return 0;
        int count = 0;
        for (int w = 0; w < lijst.length(); ++w) {
            JSONObject blok = lijst.getJSONObject(w);
            int s = series;
            if (s == ALL_SERIES) {
                JSONObject aquo = blok.optJSONObject("AquoMetadata");
                s = indexOf(aquo != null ? aquo.optString("ProcesType", "") : "");
                if (s < 0) continue;
            }
            JSONArray metingen = blok.optJSONArray("MetingenLijst");
            if (metingen == null) continue;
            for (int i = 0; i < metingen.length(); ++i) {
                JSONObject m = metingen.getJSONObject(i);
                JSONObject mw = m.optJSONObject("Meetwaarde");
                if (mw == null || !mw.has("Waarde_Numeriek") || mw.isNull("Waarde_Numeriek")) continue;
                long t = WaterData.parseIsoTime(m.optString("Tijdstip", ""));
                if (t == Long.MIN_VALUE) continue;
                // Geen metingen na "nu" (kan alleen met een vaste klok, zoals voor schermafdrukken)
                if (s == WaterData.METING && t > out.fetchedAt) continue;
                if (out.put(s, t, mw.getDouble("Waarde_Numeriek"))) ++count;
            }
        }
        return count;
    }

    private static int indexOf(String procesType) {
        for (int i = 0; i < PROCES_TYPE.length; ++i) if (PROCES_TYPE[i].equals(procesType)) return i;
        return -1;
    }

    static String readAll(InputStream in, int expected, String name) throws IOException {
        // Meteen groot genoeg, zodat de buffer niet steeds verdubbelt
        ByteArrayOutputStream buf = new ByteArrayOutputStream(expected > 0 && expected <= MAX_RESPONSE_BYTES
                ? expected : 64 * 1024);
        byte[] b = new byte[16384];
        int n;
        while ((n = in.read(b)) > 0) {
            buf.write(b, 0, n);
            if (buf.size() > MAX_RESPONSE_BYTES) throw new RwsException(name + ": " + L.t("antwoord te groot"));
        }
        return new String(buf.toByteArray(), StandardCharsets.UTF_8);
    }
}
