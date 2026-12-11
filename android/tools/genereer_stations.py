#!/usr/bin/env python3
"""Genereer app/src/main/java/.../Stations.java uit de bewaarde meetpuntenlijsten.

    python3 tools/genereer_stations.py

Invoer (in tools/):
  stations_2026-12-04.json      alle meetpunten waar Rijkswaterstaat op 4 december 2026
                                een waterhoogte t.o.v. NAP mat (meting in de laatste 6 uur),
                                met per meetpunt of de verwachting (v) en het astronomisch
                                getij (a) toen ook geleverd werden.
                                Velden: [code, naam, lat, lon, "va"]
  stations_alle_drie_2026-12-02.json
                                de 61 meetpunten die volgens de catalogus meting, verwachting
                                en astronomisch getij hebben (de lijst van de firmware). Die
                                blijven er altijd in, ook als een reeks even niet geleverd wordt.
  stations_extra_2026-12-10.json
                                meetpunten die op 10 december 2026 bij een nieuwe scan van de
                                catalogus live bleken maar in de lijst van 4 december ontbraken:
                                de platforms op de Noordzee (hoogte t.o.v. MSL in plaats van NAP,
                                vlag m; k = op zee, telt als volwaardig) en o.a. Epen Geul Cottessen
                                (waarden boven 9000 cm NAP werden eerder als foutwaarde gezien).
  grenzen_2026-12-02.json       grenswaarden van Waterinfo (zie de firmware).

De lijst is gemaakt door de catalogus (METADATASERVICES/OphalenCatalogus) op te halen,
alle locaties met WATHTE/NAP/OW-meting te nemen en per locatie de laatste 6 uur meting en
de komende 24 uur verwachting en astronomisch getij op te vragen. De API is alleen vanaf
een gewone internetverbinding bereikbaar; het ophalen zelf staat in README.md.
"""
import json
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
UIT = TOOLS.parent / "app/src/main/java/io/github/docnl/waterstand/Stations.java"


def java_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    actief = json.loads((TOOLS / "stations_2026-12-04.json").read_text())
    drie = json.loads((TOOLS / "stations_alle_drie_2026-12-02.json").read_text())
    grenzen = json.loads((TOOLS / "grenzen_2026-12-02.json").read_text())

    getij = {s[0] for s in drie}  # volgens de catalogus een getijstation
    rijen = {s[0]: list(s) for s in actief}
    for s in json.loads((TOOLS / "stations_extra_2026-12-10.json").read_text()):
        rijen.setdefault(s[0], list(s))
    for code, naam, lat, lon in drie:
        if code not in rijen:
            rijen[code] = [code, naam, lat, lon, "va"]

    regels = []
    for code in sorted(rijen):
        _, naam, lat, lon, f = rijen[code]
        vlag = []
        if "v" in f:
            vlag.append("V")
        if "a" in f:
            vlag.append("A")
        if (code in getij or "a" in f) and "m" not in f:
            vlag.append("T")
        if "k" in f:
            vlag.append("K")
        if "m" in f:
            vlag.append("M")
        flags = " | ".join(vlag) if vlag else "0"
        g = grenzen.get(code)
        extra = ", " + ", ".join(str(x) for x in g) if g else ""
        regels.append(f"        new Station({java_str(code)}, {java_str(naam)}, {lat}, {lon}, {flags}{extra}),")

    UIT.write_text(TEMPLATE.replace("%RIJEN%", "\n".join(regels)).replace("%N%", str(len(rijen))))
    print(f"{len(rijen)} meetpunten geschreven naar {UIT}")


TEMPLATE = """package io.github.docnl.waterstand;

/**
 * Meetpunten van Rijkswaterstaat met een gemeten waterhoogte t.o.v. NAP of, op de Noordzee,
 * t.o.v. gemiddeld zeeniveau (MSL) (%N% stuks), met
 * welke andere reeksen ze leveren en de grenswaarden van Waterinfo (licht verhoogd,
 * verhoogd, hoogwater, extreem; 0 = geen).
 * Automatisch gegenereerd door tools/genereer_stations.py. Niet met de hand aanpassen.
 *
 * Duitsland (PEGELONLINE, Pegel.java) en België (HIC, Hic.java) komen erbij als die landen in
 * de instellingen aan staan: {@link #ALL} bevat alleen de meetpunten van actieve landen.
 */
public final class Stations {
    /** Levert een verwachting. */
    public static final int V = 1;
    /** Levert een astronomisch getij. */
    public static final int A = 2;
    /** Getijstation volgens de catalogus: ontbreekt het astronomisch getij even, dan mag dat van een buur komen. */
    public static final int T = 4;
    /** Aan zee of in getijwater zonder verwachting (Duitse kust): telt toch als volwaardig meetpunt. */
    public static final int K = 8;
    /** Hoogte t.o.v. gemiddeld zeeniveau (MSL) in plaats van NAP: de platforms op de Noordzee. */
    public static final int M = 16;

    /** Landen: code, naam, standaard aan. */
    public static final String NL = "nl", DE = "de", BE = "be";
    public static final String[] LANDEN = {NL, DE, BE};

    public static String landNaam(String land) {
        return DE.equals(land) ? "Duitsland" : BE.equals(land) ? "België" : "Nederland";
    }

    public static final class Station {
        public final String code, naam;
        public final double lat, lon;
        public final int flags;
        public final int[] grenzen;
        /** "nl", "de" of "be". */
        public final String land;
        /** Water (rivier, kanaal) als extra regel in de lijst, of null. */
        public final String water;

        Station(String code, String naam, double lat, double lon, int flags, int... grenzen) {
            this(code, naam, lat, lon, flags, NL, null, grenzen);
        }

        Station(String code, String naam, double lat, double lon, int flags, String land, String water,
                int... grenzen) {
            this.code = code;
            this.naam = naam;
            this.lat = lat;
            this.lon = lon;
            this.flags = flags;
            this.grenzen = grenzen.length == 4 ? grenzen : null;
            this.land = land;
            this.water = water;
        }

        /** Eenheid naast het grote getal: NAP (op zee MSL), in Duitsland de peilschaal, in België TAW. */
        public String eenheid() {
            return DE.equals(land) ? "cm pegel" : BE.equals(land) ? "cm TAW" : has(M) ? "cm MSL" : "cm NAP";
        }

        /** Hoedanigheid bij Rijkswaterstaat: NAP, of MSL op de Noordzee. */
        public String hoedanigheid() {
            return has(M) ? "MSL" : "NAP";
        }

        public boolean isNl() {
            return NL.equals(land);
        }

        public boolean has(int flag) {
            return (flags & flag) != 0;
        }

        /** Meer dan alleen een meting: geschikt als automatisch gekozen meetpunt. */
        public boolean full() {
            return (flags & (V | A | K)) != 0;
        }
    }

    /** Nederlandse meetpunten van Rijkswaterstaat. */
    public static final Station[] NL_STATIONS = {
%RIJEN%
    };

    /** Meetpunten van de landen die aan staan (minstens een). */
    public static volatile Station[] ALL = NL_STATIONS;

    private Stations() {}

    /** Opnieuw samenstellen na een andere landkeuze of een nieuwe Duitse lijst. */
    public static void setActive(boolean nl, boolean de, boolean be) {
        java.util.List<Station> l = new java.util.ArrayList<>();
        if (nl) l.addAll(java.util.Arrays.asList(NL_STATIONS));
        if (de) l.addAll(java.util.Arrays.asList(Pegel.stations()));
        if (be) l.addAll(java.util.Arrays.asList(Hic.STATIONS));
        ALL = l.isEmpty() ? NL_STATIONS : l.toArray(new Station[0]);
    }

    /** Zoekt in alle landen, ook die uit staan: een vast gekozen meetpunt blijft zo vindbaar. */
    public static Station find(String code) {
        if (code == null) return null;
        Station[] in = code.startsWith(Pegel.PREFIX) ? Pegel.stations()
                : code.startsWith(Hic.PREFIX) ? Hic.STATIONS : NL_STATIONS;
        for (Station s : in) if (s.code.equals(code)) return s;
        return null;
    }

    /** Afstand hemelsbreed in km. */
    public static double distanceKm(double lat, double lon, Station st) {
        final double R = 6371.0, r = Math.PI / 180.0;
        double dLat = (st.lat - lat) * r, dLon = (st.lon - lon) * r;
        double a = Math.sin(dLat / 2) * Math.sin(dLat / 2)
                + Math.cos(lat * r) * Math.cos(st.lat * r) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
        return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    }

    /** Alle meetpunten, de dichtstbijzijnde eerst. */
    public static java.util.List<Station> byDistance(final double lat, final double lon) {
        java.util.List<Station> list = new java.util.ArrayList<>(java.util.Arrays.asList(ALL));
        java.util.Collections.sort(list, new java.util.Comparator<Station>() {
            @Override
            public int compare(Station a, Station b) {
                return Double.compare(distanceKm(lat, lon, a), distanceKm(lat, lon, b));
            }
        });
        return list;
    }

    /**
     * Dichtstbijzijnde meetpunt voor de automatische keuze. Zonder kale meetpunten (alleen
     * meting) altijd een meetpunt met verwachting of astronomisch getij; met kale meetpunten
     * mag een kaal meetpunt het worden als het minstens 5 km dichterbij ligt.
     */
    public static Station nearest(double lat, double lon, boolean includeBare) {
        Station full = null, any = null;
        double fullDist = Double.MAX_VALUE, anyDist = Double.MAX_VALUE;
        for (Station s : ALL) {
            double d = distanceKm(lat, lon, s);
            if (d < anyDist) {
                anyDist = d;
                any = s;
            }
            if (s.full() && d < fullDist) {
                fullDist = d;
                full = s;
            }
        }
        if (!includeBare) return full;
        return full != null && fullDist - anyDist < 5 ? full : any;
    }

    /** Zonder kale meetpunten. */
    public static Station nearest(double lat, double lon) {
        return nearest(lat, lon, false);
    }
}
"""

if __name__ == "__main__":
    main()
