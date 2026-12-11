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
 * Belgische getijpunten (kust, Zeeschelde en zijrivieren) via de webservices van het
 * Hydrologisch Informatiecentrum (HIC) van het Waterbouwkundig Laboratorium, Vlaanderen.
 * Per meetpunt drie reeksen in één verzoek: meting (Pv.10), verwachting (KT-Last) en
 * astronomisch getij (Astro.10). Waarden in m TAW; de app toont cm TAW.
 *
 * Het HIC staat vrij gebruik toe voor sporadisch opvragen; voor geautomatiseerd gebruik vragen ze
 * een token. Marc koos (8 dec 2026) om eerst zonder token te beginnen. Bronvermelding verplicht.
 */
public final class Hic {
    static final String BASE = "https://hicws.vlaanderen.be/KiWIS/KiWIS?service=kisters&type=queryServices&datasource=4&format=json";
    public static final String INFO_URL = "https://hicws.vlaanderen.be/";
    public static final String BRON = "Waterbouwkundig Laboratorium, metingen en voorspellingen uit de databank van het Hydrologisch InformatieCentrum";
    /** Bron in de taal van de app. */
    static String bron() {
        return L.t("Waterbouwkundig Laboratorium, metingen en voorspellingen uit de databank van het Hydrologisch InformatieCentrum");
    }

    public static final String PREFIX = "be.";
    private static final int F = Stations.V | Stations.A | Stations.T;

    private Hic() {}

    public static final Stations.Station[] STATIONS = {
        new Stations.Station(PREFIX + "ZLD-1069", "Zeebrugge", 51.3464, 3.2004, F, Stations.BE, "Noordzee"),
        new Stations.Station(PREFIX + "OST-1069", "Oostende", 51.2343, 2.9267, F, Stations.BE, "Noordzee"),
        new Stations.Station(PREFIX + "NPT-1069", "Nieuwpoort", 51.1500, 2.7281, F, Stations.BE, "Noordzee"),
        new Stations.Station(PREFIX + "zes01a-1066", "Prosperpolder", 51.3483, 4.2379, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes10a-1066", "Liefkenshoek", 51.2964, 4.2860, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes14a-1066", "Kallosluis", 51.2680, 4.2985, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes21a-1066", "Antwerpen (Loodsgebouw)", 51.2275, 4.3999, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes28a-1066", "Hemiksem", 51.1433, 4.3301, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes36a-1066", "Temse", 51.1228, 4.2187, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes39a-1066", "Driegoten", 51.0926, 4.1710, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes42a-1066", "Sint-Amands", 51.0526, 4.1972, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes47a-1066", "Dendermonde", 51.0346, 4.1039, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes48y-1066", "Schoonaarde Brug", 51.0054, 4.0121, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes52a-1066", "Uitbergen", 51.0127, 3.9597, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes55c-1066", "Wetteren Brug", 51.0071, 3.8767, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "zes57a-1066", "Melle", 51.0043, 3.8053, F, Stations.BE, "Zeeschelde"),
        new Stations.Station(PREFIX + "dur01a-1066", "Tielrode", 51.1096, 4.1739, F, Stations.BE, "Durme"),
        new Stations.Station(PREFIX + "dur01x-1066", "Hamme", 51.1063, 4.1442, F, Stations.BE, "Durme"),
        new Stations.Station(PREFIX + "dur05a-1066", "Waasmunster Manta", 51.1079, 4.0671, F, Stations.BE, "Durme"),
        new Stations.Station(PREFIX + "bnt01c-1066", "Rumst", 51.0734, 4.4244, F, Stations.BE, "Nete"),
        new Stations.Station(PREFIX + "bnt03a-1066", "Duffel Sluis", 51.1091, 4.5302, F, Stations.BE, "Nete"),
        new Stations.Station(PREFIX + "bnt07a-1066", "Lier Molbrug", 51.1264, 4.5718, F, Stations.BE, "Nete"),
        new Stations.Station(PREFIX + "knt01a-1066", "Emblem", 51.1580, 4.6086, F, Stations.BE, "Kleine Nete"),
        new Stations.Station(PREFIX + "gnt02a-1066", "Kessel", 51.1272, 4.6490, F, Stations.BE, "Grote Nete"),
        new Stations.Station(PREFIX + "dij06a-1066", "Mechelen Benedensluis", 51.0338, 4.4671, F, Stations.BE, "Dijle"),
        new Stations.Station(PREFIX + "zen01a-1066", "Hombeek", 51.0152, 4.4489, F, Stations.BE, "Zenne"),
        new Stations.Station(PREFIX + "zen02a-1066", "Zemst", 50.9952, 4.4641, F, Stations.BE, "Zenne"),
    };

    /** Meetpunt -> {meting, verwachting, astronomisch} (ts_id's, opgezocht op 8 dec 2026). */
    private static final Map<String, String[]> REEKSEN = new HashMap<>();

    static {
        REEKSEN.put(PREFIX + "ZLD-1069", new String[] {"56189010", "96872010", "88658010"});
        REEKSEN.put(PREFIX + "OST-1069", new String[] {"55175010", "96861010", "84306010"});
        REEKSEN.put(PREFIX + "NPT-1069", new String[] {"55150010", "96860010", "88662010"});
        REEKSEN.put(PREFIX + "zes01a-1066", new String[] {"56088010", "96862010", "112702010"});
        REEKSEN.put(PREFIX + "zes10a-1066", new String[] {"54936010", "96854010", "112672010"});
        REEKSEN.put(PREFIX + "zes14a-1066", new String[] {"54606010", "96853010", "112666010"});
        REEKSEN.put(PREFIX + "zes21a-1066", new String[] {"53989010", "96842010", "112650010"});
        REEKSEN.put(PREFIX + "zes28a-1066", new String[] {"54493010", "96851010", "112662010"});
        REEKSEN.put(PREFIX + "zes36a-1066", new String[] {"55493010", "96865010", "112688010"});
        REEKSEN.put(PREFIX + "zes39a-1066", new String[] {"102376010", "99057010", "112656010"});
        REEKSEN.put(PREFIX + "zes42a-1066", new String[] {"55419010", "96864010", "112686010"});
        REEKSEN.put(PREFIX + "zes47a-1066", new String[] {"54186010", "96847010", "112654010"});
        REEKSEN.put(PREFIX + "zes48y-1066", new String[] {"129633010", "129590010", "129601010"});
        REEKSEN.put(PREFIX + "zes52a-1066", new String[] {"102435010", "99065010", "112692010"});
        REEKSEN.put(PREFIX + "zes55c-1066", new String[] {"101631010", "101695010", "112698010"});
        REEKSEN.put(PREFIX + "zes57a-1066", new String[] {"116528010", "96858010", "112678010"});
        REEKSEN.put(PREFIX + "dur01a-1066", new String[] {"55565010", "96867010", "112690010"});
        REEKSEN.put(PREFIX + "dur01x-1066", new String[] {"117472010", "117489010", "123977010"});
        REEKSEN.put(PREFIX + "dur05a-1066", new String[] {"55854010", "96869010", "112694010"});
        REEKSEN.put(PREFIX + "bnt01c-1066", new String[] {"114021010", "114055010", "114062010"});
        REEKSEN.put(PREFIX + "bnt03a-1066", new String[] {"54283010", "96848010", "112658010"});
        REEKSEN.put(PREFIX + "bnt07a-1066", new String[] {"54823010", "96855010", "112670010"});
        REEKSEN.put(PREFIX + "knt01a-1066", new String[] {"54366010", "96849010", "112660010"});
        REEKSEN.put(PREFIX + "gnt02a-1066", new String[] {"54693010", "99034010", "112668010"});
        REEKSEN.put(PREFIX + "dij06a-1066", new String[] {"54980010", "96856010", "112674010"});
        REEKSEN.put(PREFIX + "zen01a-1066", new String[] {"54580010", "96852010", "112664010"});
        REEKSEN.put(PREFIX + "zen02a-1066", new String[] {"56227010", "96873010", "112704010"});
    }

    public static WaterData fetchAll(String code, long now) throws IOException {
        String[] r = REEKSEN.get(code);
        if (r == null) throw new Rws.RwsException("HIC: " + L.t("onbekend meetpunt"));
        WaterData d = new WaterData(now);
        String json = Pegel.get(BASE + "&request=getTimeseriesValues&ts_id=" + r[0] + "," + r[1] + "," + r[2]
                + "&from=" + Pegel.isoQuery(d.gridStart) + "&to=" + Pegel.isoQuery(d.gridEnd()), false);
        try {
            JSONArray lijst = new JSONArray(json);
            for (int i = 0; i < lijst.length(); i++) {
                JSONObject reeks = lijst.getJSONObject(i);
                String id = reeks.optString("ts_id");
                int series = id.equals(r[0]) ? WaterData.METING : id.equals(r[1]) ? WaterData.VERWACHTING
                        : id.equals(r[2]) ? WaterData.ASTRONOMISCH : -1;
                JSONArray rows = reeks.optJSONArray("data");
                if (series < 0 || rows == null) continue;
                List<long[]> pts = new ArrayList<>();
                for (int k = 0; k < rows.length(); k++) {
                    JSONArray row = rows.optJSONArray(k);
                    if (row == null || row.length() < 2 || row.isNull(1)) continue;
                    long t = WaterData.parseIsoTime(row.optString(0, ""));
                    double v = row.optDouble(1, Double.NaN);
                    if (t == Long.MIN_VALUE || Double.isNaN(v)) continue;
                    pts.add(new long[] {t, Double.doubleToLongBits(v * 100)});  // m TAW -> cm TAW
                }
                Pegel.sort(pts);
                Pegel.resample(pts, series, d, series == WaterData.METING ? 3600 : 3 * 3600);
            }
        } catch (JSONException e) {
            throw new Rws.RwsException("HIC: " + L.t("onleesbaar antwoord"));
        }
        d.valid = true;
        return d;
    }
}
