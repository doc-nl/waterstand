package io.github.docnl.waterstand;

import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.Callable;
import java.util.concurrent.Future;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Watertemperatuur en rivierafvoer van Rijkswaterstaat, als extra bij de waterstand.
 * <ul>
 * <li>Watertemperatuur (grootheid T): van het dichtstbijzijnde meetpunt dat die live meet. De
 * meeste waterstandmeetpunten meten zelf geen temperatuur.</li>
 * <li>Afvoer (grootheid Q, m³/s): Rijn bij Lobith en Maas bij Megen, met de verwachting van
 * Rijkswaterstaat voor de komende twee dagen. Handig als achtergrond bij hoog water.</li>
 * </ul>
 * Zelfde logica als Extra.swift van de iOS-app.
 */
public final class Extra {
    private Extra() {}

    public static final class Place {
        public final String code, naam;
        public final double lat, lon;

        Place(String code, String naam, double lat, double lon) {
            this.code = code;
            this.naam = naam;
            this.lat = lat;
            this.lon = lon;
        }
    }

    /** Verder weg dan dit tonen we geen watertemperatuur: dat zegt dan weinig over jouw water. */
    static final double MAX_TEMP_KM = 40;

    public static final class River {
        public final String label, plaats, code;

        River(String label, String plaats, String code) {
            this.label = label;
            this.plaats = plaats;
            this.code = code;
        }
    }

    static final River[] RIVERS = {
        new River("Rijn", "Lobith", "lobith.bovenrijn.tolkamer"),
        new River("Maas", "Megen", "megen.maas"),
    };

    public static final class Temp {
        public final Place place;
        public final double km, value;  // °C
        public final long time;
        /** Verschil met 24 uur eerder (°C), of NaN als dat er niet is. */
        public final double change24h;

        Temp(Place place, double km, double value, long time, double change24h) {
            this.place = place;
            this.km = km;
            this.value = value;
            this.time = time;
            this.change24h = change24h;
        }
    }

    public static final class Flow {
        public final River river;
        public final double value;  // m³/s, laatste meting
        public final long time;
        /** Verwachting over 24 uur (NaN = geen), en de hoogste verwachting in de komende 48 uur. */
        public final double in24h, peak;
        public final long peakTime;

        Flow(River river, double value, long time, double in24h, double peak, long peakTime) {
            this.river = river;
            this.value = value;
            this.time = time;
            this.in24h = in24h;
            this.peak = peak;
            this.peakTime = peakTime;
        }
    }

    public static final class Info {
        public Temp temp;
        public final List<Flow> flows = new ArrayList<>();
        /** Wind op de plek van het meetpunt (Open-Meteo, zie Wind.java); null als uit of niet gelukt. */
        public Wind.Info wind;
        public long fetchedAt;

        public boolean isEmpty() {
            return temp == null && flows.isEmpty() && wind == null;
        }
    }

    /** Een meting: tijd (UTC-seconden) en waarde. */
    static final class Point {
        final long t;
        final double v;

        Point(long t, double v) {
            this.t = t;
            this.v = v;
        }
    }

    static double km(double lat1, double lon1, double lat2, double lon2) {
        double r = 6371.0, rad = Math.PI / 180;
        double x = (lon2 - lon1) * rad * Math.cos((lat1 + lat2) / 2 * rad);
        double y = (lat2 - lat1) * rad;
        return r * Math.sqrt(x * x + y * y);
    }

    /** Dichtstbijzijnde meetpunten met watertemperatuur, binnen {@value #MAX_TEMP_KM} km. */
    static List<Place> tempPlaces(final double lat, final double lon) {
        List<Place> r = new ArrayList<>();
        for (Place p : TEMP_STATIONS) if (km(lat, lon, p.lat, p.lon) <= MAX_TEMP_KM) r.add(p);
        Collections.sort(r, new Comparator<Place>() {
            @Override
            public int compare(Place a, Place b) {
                return Double.compare(km(lat, lon, a.lat, a.lon), km(lat, lon, b.lat, b.lon));
            }
        });
        return r;
    }

    /**
     * Haalt alles op (blokkeert; niet op de hoofdthread). Fouten per onderdeel worden ingeslikt:
     * dan ontbreekt dat stukje. Temperatuur en beide rivieren gaan tegelijk de deur uit.
     */
    public static Info fetch(final double lat, final double lon, final long now) {
        return fetch(lat, lon, now, true, false);
    }

    /** rws: temperatuur en afvoer ophalen (alleen zinvol in Nederland); wind: wind van Open-Meteo. */
    public static Info fetch(final double lat, final double lon, final long now, boolean rws, boolean wind) {
        Future<Temp> temp = !rws ? null : Rws.POOL.submit(new Callable<Temp>() {
            @Override
            public Temp call() {
                return fetchTemp(lat, lon, now);
            }
        });
        Future<Wind.Info> windF = !wind ? null : Rws.POOL.submit(new Callable<Wind.Info>() {
            @Override
            public Wind.Info call() {
                return Wind.fetch(lat, lon);
            }
        });
        List<Future<Flow>> flows = new ArrayList<>();
        if (rws) for (final River river : RIVERS) {
            flows.add(Rws.POOL.submit(new Callable<Flow>() {
                @Override
                public Flow call() {
                    return fetchFlow(river, now);
                }
            }));
        }
        Info d = new Info();
        d.fetchedAt = now;
        try {
            if (temp != null) d.temp = temp.get();
            for (Future<Flow> f : flows) {
                Flow fl = f.get();
                if (fl != null) d.flows.add(fl);
            }
        } catch (Exception e) {
            // wat er is, is er
        }
        try {
            if (windF != null) d.wind = windF.get();
        } catch (Exception e) {
            // dan zonder wind
        }
        return d;
    }

    /** Watertemperatuur: de dichtstbijzijnde drie meetpunten op volgorde (sommige liggen tijdelijk stil). */
    static Temp fetchTemp(double lat, double lon, long now) {
        List<Place> places = tempPlaces(lat, lon);
        for (int i = 0; i < places.size() && i < 3; ++i) {
            Place p = places.get(i);
            try {
                Temp t = temp(series(p.code, "T", "oC", "meting", now - 26 * 3600, now), p,
                        km(lat, lon, p.lat, p.lon), now);
                if (t != null) return t;
            } catch (Exception ignored) {
                // volgende
            }
        }
        return null;
    }

    /** Temperatuur uit een reeks: de laatste waarde (hooguit 3 uur oud) en het verschil met 24 uur eerder. */
    static Temp temp(List<Point> s, Place place, double km, long now) {
        if (s.isEmpty()) return null;
        Point last = s.get(s.size() - 1);
        if (now - last.t > 3 * 3600) return null;
        Point before = null;
        for (Point p : s) if (p.t <= last.t - 24 * 3600 + 900) before = p;
        double change = before != null && last.t - before.t >= 22 * 3600 ? last.v - before.v : Double.NaN;
        return new Temp(place, km, last.v, last.t, change);
    }

    /** Afvoer van een rivier: meting en verwachting. */
    static Flow fetchFlow(River river, long now) {
        List<Point> m, v;
        try {
            m = series(river.code, "Q", "m3/s", "meting", now - 6 * 3600, now);
        } catch (Exception e) {
            return null;
        }
        try {
            v = series(river.code, "Q", "m3/s", "verwachting", now, now + 49 * 3600);
        } catch (Exception e) {
            v = new ArrayList<>();
        }
        return flow(river, m, v, now);
    }

    /** Afvoer uit meting en verwachting. Apart, zodat het zonder netwerk te testen is. */
    static Flow flow(River river, List<Point> meting, List<Point> v, long now) {
        if (meting.isEmpty()) return null;
        Point last = meting.get(meting.size() - 1);
        if (now - last.t > 6 * 3600) return null;
        Point in24 = null, peak = null;
        long target = now + 86400;
        for (Point p : v) {
            if (in24 == null || Math.abs(p.t - target) < Math.abs(in24.t - target)) in24 = p;
            if (peak == null || p.v > peak.v) peak = p;
        }
        return new Flow(river, last.v, last.t,
                in24 != null && Math.abs(in24.t - target) <= 3 * 3600 ? in24.v : Double.NaN,
                peak != null ? peak.v : Double.NaN, peak != null ? peak.t : 0);
    }

    /** Eén reeks, oplopend in tijd (zie {@link #parse}). */
    static List<Point> series(String code, String grootheid, String eenheid, String proces, long from, long to)
            throws java.io.IOException {
        String payload;
        try {
            payload = Rws.post(requestBody(code, grootheid, eenheid, proces, from, to), grootheid);
        } catch (JSONException e) {
            throw new Rws.RwsException(grootheid + ": " + L.t("aanvraag mislukt"));
        }
        if (payload == null) return new ArrayList<>();
        return parse(payload);
    }

    static String requestBody(String code, String grootheid, String eenheid, String proces, long from, long to)
            throws JSONException {
        JSONObject aquo = new JSONObject()
                .put("Compartiment", new JSONObject().put("Code", "OW"))
                .put("Grootheid", new JSONObject().put("Code", grootheid))
                .put("Eenheid", new JSONObject().put("Code", eenheid))
                .put("ProcesType", proces);
        return new JSONObject()
                .put("Locatie", new JSONObject().put("Code", code))
                .put("AquoPlusWaarnemingMetadata", new JSONObject().put("AquoMetadata", aquo))
                .put("Periode", new JSONObject()
                        .put("Begindatumtijd", WaterData.formatIsoTime(from))
                        .put("Einddatumtijd", WaterData.formatIsoTime(to)))
                .toString();
    }

    /** Een reeks mag zoveel ouder zijn dan de nieuwste en toch gekozen worden omdat hij minder diep meet. */
    static final long MAX_DEPTH_LAG_SECONDS = 3 * 3600;

    /**
     * Kiest uit de reeksen in een antwoord de minst diepe opname (Bemonsteringshoogte het dichtst
     * bij 0), tenzij die meer dan drie uur achterloopt op de nieuwste reeks; dan de minst diepe van
     * de reeksen die wel bij zijn. Onbekende hoogte (-999999999) telt als diepst.
     */
    static List<Point> parse(String payload) {
        List<Point> pick = new ArrayList<>();
        try {
            JSONObject doc = new JSONObject(payload);
            JSONArray lijst = doc.optJSONArray("WaarnemingenLijst");
            if (lijst == null) return pick;
            List<List<Point>> all = new ArrayList<>();
            List<Double> depths = new ArrayList<>();
            for (int w = 0; w < lijst.length(); ++w) {
                JSONArray metingen = lijst.getJSONObject(w).optJSONArray("MetingenLijst");
                if (metingen == null) continue;
                List<Point> s = new ArrayList<>();
                double depth = Double.POSITIVE_INFINITY;
                for (int i = 0; i < metingen.length(); ++i) {
                    JSONObject m = metingen.getJSONObject(i);
                    if (Double.isInfinite(depth)) {
                        JSONObject meta = m.optJSONObject("WaarnemingMetadata");
                        if (meta != null) {
                            try {
                                double h = Double.parseDouble(meta.optString("Bemonsteringshoogte", "x"));
                                if (Math.abs(h) < 9e8) depth = Math.abs(h);
                            } catch (NumberFormatException ignored) {
                                // onbekend
                            }
                        }
                    }
                    JSONObject mw = m.optJSONObject("Meetwaarde");
                    if (mw == null || !mw.has("Waarde_Numeriek") || mw.isNull("Waarde_Numeriek")) continue;
                    long t = WaterData.parseIsoTime(m.optString("Tijdstip", ""));
                    if (t == Long.MIN_VALUE) continue;
                    double v = mw.getDouble("Waarde_Numeriek");
                    if (v > 9e8 || v < -9e8) continue;  // 999999999 = geen waarde
                    s.add(new Point(t, v));
                }
                Collections.sort(s, new Comparator<Point>() {
                    @Override
                    public int compare(Point a, Point b) {
                        return Long.compare(a.t, b.t);
                    }
                });
                if (!s.isEmpty()) {
                    all.add(s);
                    depths.add(depth);
                }
            }
            long newest = Long.MIN_VALUE;
            for (List<Point> s : all) newest = Math.max(newest, s.get(s.size() - 1).t);
            int best = -1;
            for (int i = 0; i < all.size(); ++i) {
                long lastT = all.get(i).get(all.get(i).size() - 1).t;
                if (newest - lastT > MAX_DEPTH_LAG_SECONDS) continue;
                if (best < 0) {
                    best = i;
                    continue;
                }
                double a = depths.get(i), b = depths.get(best);
                long bestT = all.get(best).get(all.get(best).size() - 1).t;
                // Minst diep eerst; bij gelijke diepte de nieuwste
                if (a < b || (a == b && lastT > bestT)) best = i;
            }
            if (best >= 0) pick = all.get(best);
        } catch (JSONException e) {
            // onleesbaar: geen reeks
        }
        return pick;
    }

    // ---- Opmaak ---------------------------------------------------------------------------

    /** "6,2 °C" */
    public static String celsius(double v) {
        return L.decimaal("%.1f", v).replace("-", Format.MINUS) + " °C";
    }

    /** "+0,4" (verschil in °C) */
    public static String signedCelsius(double v) {
        return L.decimaal("%+.1f", v).replace("-", Format.MINUS);
    }

    /** "1.110 m³/s" (afgerond, met punt voor duizendtallen) */
    public static String flow(double v) {
        return java.text.NumberFormat.getIntegerInstance(L.locale()).format(Math.round(v)) + " m³/s";
    }

    /** Pijl voor de verwachte verandering: stijgend, dalend of gelijk (binnen 5 %). */
    /** Hetzelfde als arrow, maar om voor te lezen: "neemt toe", "neemt af", "blijft gelijk" (of leeg). */
    public static String arrowSpoken(double now, double later) {
        if (Double.isNaN(later) || now <= 0) return "";
        double r = (later - now) / now;
        return r > 0.05 ? L.t("neemt toe") : r < -0.05 ? L.t("neemt af") : L.t("blijft gelijk");
    }

    public static String arrow(double now, double later) {
        if (Double.isNaN(later) || now <= 0) return "";
        double r = (later - now) / now;
        return r > 0.05 ? "\u2197" : r < -0.05 ? "\u2198" : "\u2192";
    }

    private static Place p(String code, String naam, double lat, double lon) {
        return new Place(code, naam, lat, lon);
    }

    /**
     * Meetpunten van Rijkswaterstaat die op 6 dec 2026 live watertemperatuur (grootheid T,
     * oppervlaktewater) leverden; zelfde lijst als TempStations.swift. Bonaire is weggelaten.
     */
    static final Place[] TEMP_STATIONS = {
        p("ameland.nes", "Ameland, Nes", 53.4298, 5.7594),
        p("amerongen.boven", "Amerongen, boven", 51.9753, 5.4125),
        p("amsterdam.ndsmwerf", "Amsterdam, NDSM werf", 52.3999, 4.888),
        p("amsterdam.schellingwouderbrug", "Amsterdam, Schellingwouderbrug", 52.3787, 4.9675),
        p("andijk", "Andijk", 52.7503, 5.265),
        p("arnemuiden.oranjeplaat", "Arnemuiden Oranjeplaat", 51.5166, 3.7001),
        p("belfeld.boven", "Belfeld, boven", 51.3189, 6.1123),
        p("bommenede", "Bommenede", 51.7387, 3.9743),
        p("borsselealpha", "Borssele Windpark Alpha platform", 51.6999, 3.0567),
        p("brouwersdam.brouwershavensegat.2", "Brouwersdam Brouwershavense Gat 2", 51.7665, 3.6217),
        p("brouwershavensche.gat.08", "Brouwershavensche Gat 08", 51.7508, 3.8115),
        p("bruinisse.krammersluis.krammerput", "Bruinisse Krammersluis krammerput", 51.6665, 4.1863),
        p("bruinisse.krammersluis.laagbekken", "Bruinisse Krammersluis laagbekken", 51.6581, 4.16),
        p("bruinisse.krammersluis.oosterschelde.1", "Bruinisse Krammersluis sluis, Oosterschelde", 51.6614, 4.1556),
        p("bruinisse.krammersluis.volkeraknoord", "Bruinisse Krammersluis Volkerak Noord", 51.6618, 4.1625),
        p("bruinisse.krammersluis.volkerakzuid", "Bruinisse Krammersluis Volkerak Zuid", 51.6613, 4.1626),
        p("bruinisse.krammersluizen.krammernoord", "Bruinisse Krammersluizen Krammer Noord", 51.6701, 4.127),
        p("buitenbanken.west", "Buitenbanken west", 51.795, 2.9722),
        p("dantziggat.pietscheveplaat.zuid", "Dantziggat Piet Scheveplaat zuid", 53.3797, 5.7949),
        p("delden.sluis.beneden", "Delden, sluis, beneden", 52.2457, 6.6754),
        p("denhelder.marsdiep", "Den Helder, Marsdiep", 52.9644, 4.745),
        p("denhelder.waddenzee.mondingnieuwehaven", "Den Helder Waddenzee Monding Nieuwe Haven", 52.9672, 4.7936),
        p("denhoorntexel.waddenzee.gatvandestier", "Den Hoorn Texel Waddenzee Gat van de Stier", 53, 4.8283),
        p("denoever.ijsselmeer.binnenhaven", "Den Oever, IJsselmeer binnenhaven", 52.9302, 5.0475),
        p("denoever.ijsselmeer.vaargeul", "Den Oever IJsselmeer Vaargeul", 52.9044, 5.0807),
        p("denoever.waddenzee.voorhaven.kolk", "Den Oever, Waddenzee voorhaven kolk", 52.9317, 5.0458),
        p("diemen", "Diemen", 52.3494, 4.9836),
        p("diemen.muidenbrug", "Diemen Muiden brug", 52.3331, 5.0152),
        p("driel.boven", "Driel, boven", 51.9658, 5.8106),
        p("echt.kanaal", "Echt", 51.1066, 5.8493),
        p("eefde.sluis.beneden", "Eefde, sluis, beneden", 52.1591, 6.2284),
        p("eemshaven.waddenzee", "Eemshaven, Waddenzee", 53.4744, 6.8217),
        p("eierlandsegat", "Eierlandse Gat", 53.2762, 4.6603),
        p("eijsden", "Eijsden", 50.7795, 5.6987),
        p("europlatform", "Europlatform", 51.9978, 3.2751),
        p("friesekust.ijsselmeer", "Friesekust IJsselmeer", 52.8223, 5.4788),
        p("grave.boven", "Grave, boven", 51.761, 5.743),
        p("hagestein.boven", "Hagestein, boven", 51.9895, 5.1352),
        p("hank.bergschemaas", "Keizersveer", 51.7191, 4.894),
        p("haringvliet.1", "Haringvliet, Kier1", 51.7968, 4.1239),
        p("haringvliet.2", "Haringvliet, Kier2", 51.8199, 4.0741),
        p("haringvliet.3", "Haringvliet, Kier3", 51.826, 4.0512),
        p("haringvliet.4", "Haringvliet, Kier4", 51.8204, 4.0751),
        p("hengelo.oelerbrug", "Hengelo, Oelerbrug", 52.2504, 6.7673),
        p("hengelo.sluis.beneden", "Hengelo, sluis, beneden", 52.2464, 6.802),
        p("hengelo.sluis.boven", "Hengelo, sluis, boven", 52.2459, 6.8064),
        p("hoekvanholland", "Hoek van Holland", 51.9769, 4.1198),
        p("hollandsekust.noord.windparknoord", "Hollandse Kust, Noord Windpark Noord", 52.783, 4.285),
        p("hollandsekust.noord.windparkzuid", "Hollandse Kust, Noord Windpark Zuid", 52.7, 4.325),
        p("hollandsekust.zuid.alpha", "Hollandse Kust Zuid platform Alpha", 52.2325, 4.1957),
        p("hollandsekust.zuid.windparknoord", "Hollandse Kust, Zuid Windpark Noord", 52.393, 4.056),
        p("hollandsekust.zuid.windparkzuid", "Hollandse Kust, Zuid Windpark Zuid", 52.244, 4.0849),
        p("holwerd.vaargeul", "Holwerd vaargeul", 53.3983, 5.8824),
        p("ijmuiden.buitenhaven", "IJmuiden, buitenhaven", 52.463, 4.555),
        p("ijmuiden.munitiestort.1", "IJmuiden, munitiestort, 1", 52.5492, 4.057),
        p("k13a.1", "K13a meetboei", 53.2155, 3.2217),
        p("kamperland.schotsman", "Kamperland, Schotsman", 51.5816, 3.6433),
        p("kinderdijk.lek", "Kinderdijk Lek", 51.8883, 4.626),
        p("kloosterzande.baalhoek", "Kloosterzande, Baalhoek", 51.3661, 4.1026),
        p("kornwerderzand.ijsselmeer.binnenhaven", "Kornwerderzand, IJsselmeer binnenhaven", 53.0684, 5.3373),
        p("kornwerderzand.ijsselmeer.spui", "Kornwerderzand IJsselmeer spui", 53.068, 5.3287),
        p("kornwerderzand.ijsselmeer.vaargeul", "Kornwerderzand IJsselmeer vaargeul", 53.0487, 5.3448),
        p("kornwerderzand.waddenzee.voorhaven.kolk", "Kornwerderzand, Waddenzee voorhaven kolk", 53.0699, 5.3371),
        p("krimpenaandeijssel.hollandscheijssel", "Krimpen aan de IJssel, Hollandsche IJssel", 51.9165, 4.579),
        p("leeuwarden.vanharinxmakanaal", "Leeuwarden Van Harinxmakanaal", 53.1834, 5.7971),
        p("linne.stuw.boven", "Linne, stuw, boven", 51.1688, 5.9225),
        p("lith.boven", "Lith, boven", 51.81, 5.455),
        p("lobith.bovenrijn.haven", "Lobith, Bovenrijn, haven", 51.8575, 6.0837),
        p("maarssen.kanaal", "Maarssen, kanaal", 52.1338, 5.0392),
        p("maastricht.borgharen.maas.boven", "Maastricht, Borgharen, Maas, boven", 50.8688, 5.6981),
        p("makkum.sluis.buiten", "Makkum sluis buiten", 53.0545, 5.4022),
        p("markermeer.midden", "Markermeer, midden", 52.5317, 5.2312),
        p("markermeer.trintelzand", "Markermeer Trintelzand", 52.6241, 5.373),
        p("marollegat", "Marollegat", 51.4786, 4.1925),
        p("middelharnis.meetboei", "Middelharnis, meetboei", 51.7765, 4.1921),
        p("nieuwegein.lekkanaal", "Nieuwegein, lekkanaal", 52.0227, 5.113),
        p("nieuwvossemeer", "Nieuw-Vossemeer", 51.5852, 4.2013),
        p("oosterschelde.4", "Oosterschelde, 4", 51.6551, 3.6934),
        p("ossenisse", "Ossenisse", 51.4079, 3.9668),
        p("plaatvanoudetonge.oost", "Plaat van Oude Tonge, oost", 51.6725, 4.1395),
        p("rilland.antwerpskanaalpand", "Rilland, Antwerps kanaalpand", 51.4057, 4.2379),
        p("rilland.bath", "Rilland, Bath", 51.3988, 4.2101),
        p("rilland.bathsebrug", "Rilland, Bathsebrug", 51.425, 4.2312),
        p("rilland.bathsespuikanaal.inloop", "Rilland, Bathse Spuikanaal, inloop", 51.4629, 4.2258),
        p("roermond.stuw.boven", "Roermond, stuw, boven", 51.2107, 5.9829),
        p("rotterdam.brienenoordbrug", "Rotterdam, Brienenoordbrug", 51.9053, 4.5425),
        p("rotterdam.lekhaven", "Rotterdam, Lekhaven", 51.9041, 4.4296),
        p("rotterdamsehoek.ijsselmeer", "Rotterdamsehoek IJsselmeer", 52.7487, 5.552),
        p("sambeek.boven", "Sambeek, boven", 51.6322, 6.0036),
        p("sasvangent", "Sas van Gent", 51.2303, 3.8075),
        p("schaar.stroomgat", "Schaar Stroomgat", 51.6516, 3.0997),
        p("schiermonnikoog.noord", "Schiermonnikoog, noord", 53.5948, 6.1654),
        p("sintphilipsland.slaak.noord", "Sint Philipsland Slaak noord", 51.6542, 4.1539),
        p("sintphilipsland.slaak.oost", "Sint Philipsland Slaak oost", 51.6442, 4.1717),
        p("sintphilipsland.slaak.zuid", "Sint Philipsland Slaak zuid", 51.6514, 4.1511),
        p("spaarndam.zijkanaalc", "Spaarndam, Zijkanaal C", 52.4201, 4.6935),
        p("spijkenisse.beerenplaat", "Spijkenisse, Beerenplaat", 51.8396, 4.4209),
        p("stavoren.gemaalhoogland.buiten", "Stavoren gemaal Hoogland buiten", 52.8779, 5.364),
        p("stellendam.binnen", "Stellendam, binnen", 51.8267, 4.05),
        p("stellendam.buiten", "Stellendam, buiten", 51.8317, 4.0425),
        p("terneuzen.westsluis.buiten", "Terneuzen, westsluis, buiten", 51.3375, 3.8126),
        p("velsen.velserkom", "Velserkom", 52.4676, 4.6237),
        p("velsenzuid.spaarndammerpolder", "Velsen-Zuid, Spaarndammerpolder", 52.4415, 4.6971),
        p("vlaktevanderaan", "Vlakte van de Raan", 51.5037, 3.2422),
        p("vlissingen", "Vlissingen", 51.442, 3.6),
        p("westereems.west", "Westereems, west", 53.6181, 6.3667),
        p("wieringen.ijsselmeer.oost", "Wieringen IJsselmeer oost", 52.8735, 5.1189),
        p("willemstad.hollandschdiep.volkerakspuisluis", "Willemstad Hollandschdiep Volkerakspuisluis", 51.6949, 4.4218),
        p("zuidland.spui", "Zuidland, Spui", 51.8044, 4.2874),
        p("zwartsluis.zwartewater", "Zwartsluis, Zwarte Water", 52.6357, 6.076),
    };
}
