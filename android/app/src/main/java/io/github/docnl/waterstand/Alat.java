package io.github.docnl.waterstand;

import java.util.HashMap;

/**
 * Waterstand t.o.v. ALAT (Approximate Lowest Astronomical Tide; tot 1-1-2026 LAT): het vlak waarop
 * de dieptes in de zeekaarten van kust, Waddenzee en Zeeuwse wateren staan. Waterstand boven ALAT
 * plus de kaartdiepte is de echte waterdiepte. Rijkswaterstaat levert alles t.o.v. NAP; de vaste
 * afstand NAP–ALAT per meetpunt staat in AlatTabel.java (gegenereerd). Zelfde als Alat.swift.
 */
final class Alat {
    private Alat() {}

    static final String BRON = "Dienst der Hydrografie (NLLAT2018), publiek domein";
    static final String INFO_URL = "https://www.nsgi.nl/-/referentievlak-waterdiepte-lat-heet-nu-alat";
    static final int CHART_DEPTH_MIN = -500, CHART_DEPTH_MAX = 3000;

    private static HashMap<String, Integer> tabel;

    static synchronized HashMap<String, Integer> tabel() {
        if (tabel == null) tabel = AlatTabel.tabel();
        return tabel;
    }

    /**
     * Hoeveel cm NAP boven ALAT ligt bij dit meetpunt, of NONE als ALAT daar niet zinvol is (rivieren
     * zonder ALAT, meren, achter een sluis, buitenland, platforms op zee die t.o.v. MSL meten).
     */
    static int offset(Stations.Station st) {
        if (st == null || !st.isNl() || st.has(Stations.M)) return NONE;
        Integer v = tabel().get(st.code);
        return v != null ? v : NONE;
    }

    /** Als offset(), maar NONE als "Hoogte t.o.v. ALAT" uit staat. Voor de kalender en de widgets. */
    static int offsetAlsAan(android.content.Context c, Stations.Station st) {
        return c.getSharedPreferences("waterstand", android.content.Context.MODE_PRIVATE).getBoolean("alat", false)
                ? offset(st) : NONE;
    }

    static final int NONE = Integer.MIN_VALUE;

    /** Echte waterdiepte in cm: kaartdiepte (cm onder ALAT) plus de stand boven ALAT. */
    static int depth(int chartDepth, int aboveAlat) {
        return chartDepth + aboveAlat;
    }

    /** 340 -> "3,4 m" (of "3.4 m" in het Engels), -50 -> "−0,5 m". */
    static String meters(int cm) {
        return L.decimaal("%.1f", cm / 100.0).replace("-", Format.MINUS) + " m";
    }
}
