package io.github.docnl.waterstand;

import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Getij en verwachting voor de Duitse kust van het Bundesamt für Seeschifffahrt und
 * Hydrographie (BSH), WaterLevelForecast-API. Vrij te gebruiken onder CC BY 4.0, zonder account.
 * Per meetpunt een curve in stappen van 10 minuten vanaf vandaag 9:00: tidal_prediction
 * (astronomisch getij, Noordzee/Elbe/Weser/Ems, ~6 dagen) en automated_curve_forecast
 * (verwachting, 2 à 3 dagen). Hoogten in cm t.o.v. peilschaalnul, net als PEGELONLINE.
 */
public final class Bsh {
    static final String BASE = "https://gdi.bsh.de/ldproxy/rest/services/WaterLevelForecast/collections/waterlevelforecastdata/items/";
    public static final String INFO_URL = "https://gdi.bsh.de/ldproxy/rest/services/WaterLevelForecast/collections";
    public static final String BRON = "Bundesamt für Seeschifffahrt und Hydrographie (BSH)";
    static final long CACHE_MS = 30 * 60 * 1000L;

    private Bsh() {}

    static final class Item {
        final String id;
        final boolean getij, verwachting;

        Item(String id, boolean getij, boolean verwachting) {
            this.id = id;
            this.getij = getij;
            this.verwachting = verwachting;
        }
    }

    /** PEGELONLINE-nummer -> BSH-meetpunt (opgezocht op 8 dec 2026). */
    private static final Map<String, Item> ITEMS = new HashMap<>();

    private static void add(String nr, String id, boolean getij, boolean verwachting) {
        ITEMS.put(nr, new Item(id, getij, verwachting));
    }

    static {
        add("9460040", "alte_weser_leuchtturm", true, true);
        add("9650024", "althagen", false, true);
        add("9650040", "barhoeft", false, true);
        add("9650030", "barth", false, true);
        add("5980060", "belum", true, true);
        add("9340020", "borkum_fischerbalje", true, true);
        add("4970020", "brake", true, true);
        add("4910060", "bremen_oslebshausen", true, true);
        add("4910050", "bremen_wilhelm-kaisen-bruecke", true, true);
        add("4990010", "bremerhaven_alter_leuchtturm", true, true);
        add("5970050", "brokdorf", true, true);
        add("5970094", "brunsbuettel_ost", true, true);
        add("9510095", "buesum_schleuse", true, true);
        add("5990020", "cuxhaven_steubenhoeft", true, true);
        add("9570040", "dagebuell", true, true);
        add("114629", "dahme-seebruecke", false, true);
        add("9460020", "dwarsgat", true, true);
        add("9610045", "eckernfoerde", false, true);
        add("9530010", "eider-sperrwerk_aussenpegel", true, true);
        add("4970010", "elsfleth", true, true);
        add("4960080", "elsfleth_ohrt", true, true);
        add("3970010", "emden_grosse_seeschleuse", true, true);
        add("9610010", "flensburg", false, true);
        add("114528", "fuesing", false, true);
        add("5930062", "geesthacht_wehr_unterpegel", true, true);
        add("5970035", "glueckstadt", true, true);
        add("9690078", "greifswalder-oie", false, true);
        add("9650073", "greifswald-wieck", false, true);
        add("5952050", "hamburg_st-pauli", true, true);
        add("5930090", "hamburg_zollenspieker", true, true);
        add("9610070", "heiligenhafen", false, true);
        add("9510070", "helgoland_binnenhafen", true, true);
        add("9570050", "hoernum_hafen", true, true);
        add("110006", "hooge_anleger", true, true);
        add("9430020", "hooksielplate", true, true);
        add("9530020", "husum_schleuse", true, true);
        add("9610020", "kalkgrund", false, true);
        add("9610035", "kappeln", false, true);
        add("9690085", "karlshagen", false, true);
        add("9690084", "karnin", false, true);
        add("9610066", "kiel-holtenau", false, true);
        add("9610050", "kiel-leuchtturm", false, true);
        add("9670050", "kloster", false, true);
        add("9690093", "koserow", false, true);
        add("9610015", "langballigau", false, true);
        add("9670063", "lauterbach", false, true);
        add("3910010", "leerort", true, true);
        add("9570070", "list_hafen", true, true);
        add("9620090", "luebeck", false, true);
        add("9610075", "marienleuchte", false, true);
        add("9670046", "neuendorf", false, true);
        add("9610080", "neustadt", false, true);
        add("9360010", "norderney_riffgat", true, true);
        add("4960030", "oldenburg_drielake", true, true);
        add("3790010", "papenburg", true, true);
        add("9650027", "prerow", false, true);
        add("4970030", "rechtenfleth", true, true);
        add("9640018", "rostock", false, true);
        add("9690077", "ruden", false, true);
        add("9670065", "sassnitz", false, true);
        add("9510063", "scharhoernriff_bake_a", true, false);
        add("9610025", "schleimuende", false, true);
        add("9610040", "schleswig", false, true);
        add("5950090", "schulau", true, true);
        add("5970013", "stadersand", true, true);
        add("9650070", "stahlbrode", false, true);
        add("9650043", "stralsund", false, true);
        add("9670067", "thiessow", false, true);
        add("9630007", "timmendorf-poel", false, true);
        add("9620085", "travemuende", false, true);
        add("9690088", "ueckermuende", false, true);
        add("9420030", "wangerooge_nord", true, true);
        add("9640015", "warnemuende", false, true);
        add("9440020", "wilhelmshaven_alter_vorhafen", true, true);
        add("9630008", "wismar", false, true);
        add("9570010", "wittduen_hafen", true, true);
        add("9670055", "wittower-faehre", false, true);
        add("9650080", "wolgast", false, true);
    }

    static Item item(String nr) {
        return ITEMS.get(nr);
    }

    /** Extra vlaggen voor een Duits meetpunt: A met getij, V met verwachting. */
    static int flags(String nr) {
        Item i = ITEMS.get(nr);
        if (i == null) return 0;
        return (i.getij ? Stations.A : 0) | (i.verwachting ? Stations.V : 0);
    }

    static final class Curve {
        final List<long[]> getij = new ArrayList<>(), verwachting = new ArrayList<>();
        long at;
    }

    private static final Map<String, Curve> CACHE = new HashMap<>();

    /** Curve van een meetpunt (een half uur bewaard), of null als het BSH het meetpunt niet heeft. */
    static Curve curve(String nr) throws IOException {
        Item item = ITEMS.get(nr);
        if (item == null) return null;
        synchronized (CACHE) {
            Curve hit = CACHE.get(item.id);
            if (hit != null && System.currentTimeMillis() - hit.at < CACHE_MS) return hit;
        }
        String json = Pegel.get(BASE + item.id + "?f=json", false);
        Curve c = new Curve();
        try {
            JSONArray rows = new JSONObject(json).getJSONObject("properties").getJSONArray("curve");
            for (int i = 0; i < rows.length(); i++) {
                JSONObject r = rows.getJSONObject(i);
                String ts = r.optString("timestamp", "");
                if (ts.length() <= 10) continue;
                // "2026-12-08 09:00:00+01:00": spatie in plaats van T
                long t = WaterData.parseIsoTime(ts.substring(0, 10) + "T" + ts.substring(11));
                if (t == Long.MIN_VALUE) continue;
                double g = number(r.opt("tidal_prediction")), v = number(r.opt("automated_curve_forecast"));
                if (!Double.isNaN(g)) c.getij.add(new long[] {t, Double.doubleToLongBits(g)});
                if (!Double.isNaN(v)) c.verwachting.add(new long[] {t, Double.doubleToLongBits(v)});
            }
        } catch (JSONException e) {
            throw new Rws.RwsException("BSH: " + L.t("onleesbaar antwoord"));
        }
        Pegel.sort(c.getij);
        Pegel.sort(c.verwachting);
        c.at = System.currentTimeMillis();
        synchronized (CACHE) {
            CACHE.put(item.id, c);
        }
        return c;
    }

    /** Waarden komen als tekst ("509"), soms als getal. */
    private static double number(Object o) {
        if (o instanceof Number) return ((Number) o).doubleValue();
        if (o instanceof String) {
            try {
                return Double.parseDouble((String) o);
            } catch (NumberFormatException e) {
                return Double.NaN;
            }
        }
        return Double.NaN;
    }
}
