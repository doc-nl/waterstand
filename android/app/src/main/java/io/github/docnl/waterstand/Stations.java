package io.github.docnl.waterstand;

/**
 * Meetpunten van Rijkswaterstaat met meting, verwachting en astronomisch getij (WATHTE t.o.v. NAP),
 * met de grenswaarden van Waterinfo (licht verhoogd, verhoogd, hoogwater, extreem; 0 = geen).
 * Overgenomen uit include/stations.h en include/grenzen.h van de ESP32-firmware.
 */
public final class Stations {
    public static final class Station {
        public final String code, naam;
        public final double lat, lon;
        public final int[] grenzen;

        Station(String code, String naam, double lat, double lon, int... grenzen) {
            this.code = code;
            this.naam = naam;
            this.lat = lat;
            this.lon = lon;
            this.grenzen = grenzen.length == 4 ? grenzen : null;
        }
    }

    public static final Station[] ALL = {
        new Station("ameland.nes", "Ameland, Nes", 53.429766, 5.759448, 230, 245, 310, 380),
        new Station("brouwersdam.brouwershavensegat.2", "Brouwersdam Brouwershavense Gat 2", 51.766527, 3.621747, 240, 260, 320, 380),
        new Station("dalem", "Dalem", 51.822000, 5.016527, 200, 240, 375, 485),
        new Station("delfzijl", "Delfzijl", 53.328000, 6.931000, 260, 300, 380, 475),
        new Station("denhelder.marsdiep", "Den Helder, Marsdiep", 52.964359, 4.744990, 170, 190, 260, 345),
        new Station("denoever.waddenzee.voorhaven", "Den Oever, Waddenzee voorhaven", 52.931538, 5.045596),
        new Station("dordrecht.oudemaas.benedenmerwede", "Dordrecht Oude Maas, Beneden Merwede", 51.820000, 4.671000, 175, 200, 250, 275),
        new Station("eemshaven.haven", "Eemshaven, haven", 53.448702, 6.828392),
        new Station("gouda.hollandscheijssel", "Gouda Hollandsche IJssel", 52.006580, 4.719720, 210, 230, 250, 285),
        new Station("hagestein.beneden", "Hagestein, beneden", 51.993000, 5.131500, 250, 300, 400, 555),
        new Station("hank.bergschemaas", "Keizersveer", 51.719100, 4.894000, 140, 190, 235, 260),
        new Station("hansweert", "Hansweert", 51.445670, 3.997440, 340, 360, 415, 480),
        new Station("haringvliet.10", "Haringvliet, punt 10", 51.862779, 3.860561, 220, 240, 0, 0),
        new Station("harlingen.waddenzee", "Harlingen, Waddenzee", 53.175634, 5.409342, 240, 270, 330, 390),
        new Station("heesbeen", "Heesbeen", 51.735848, 5.124738, 210, 230, 300, 410),
        new Station("heinenoord.goidschalxoord", "Heinenoord, Goidschalxoord", 51.830298, 4.451622, 180, 200, 230, 260),
        new Station("hellevoetsluis", "Hellevoetsluis", 51.819724, 4.128239, 130, 151, 191, 221),
        new Station("hoekvanholland", "Hoek van Holland", 51.976899, 4.119827, 200, 220, 280, 365),
        new Station("huibertgat", "Huibertgat", 53.573750, 6.398433, 195, 220, 270, 330),
        new Station("ijmuiden.buitenhaven", "IJmuiden, buitenhaven", 52.463000, 4.555000, 180, 200, 280, 340),
        new Station("ijmuiden.noordersluis.west", "IJmuiden, noordersluis, west", 52.467800, 4.604000, 180, 200, 280, 345),
        new Station("kats.zandkreeksluis", "Kats, Zandkreeksluis", 51.543947, 3.865418),
        new Station("kloosterzande.baalhoek", "Kloosterzande, Baalhoek", 51.366086, 4.102580, 370, 390, 0, 0),
        new Station("kornwerderzand.waddenzee.buitenhaven", "Kornwerderzand Waddenzee buitenhaven", 53.074590, 5.334757),
        new Station("krimpenaandeijssel.hollandscheijssel", "Krimpen aan de IJssel, Hollandsche IJssel", 51.916500, 4.579000, 180, 200, 260, 310),
        new Station("krimpenaandelek.lek", "Krimpen aan de Lek, Lek", 51.890722, 4.628906, 210, 230, 280, 310),
        new Station("lauwersoog.waddenzee", "Lauwersoog, Waddenzee", 53.408334, 6.196046, 230, 250, 340, 400),
        new Station("lith.beneden", "Lith beneden", 51.810386, 5.432911),
        new Station("maassluis", "Maassluis", 51.917507, 4.249788, 190, 210, 280, 310),
        new Station("maasvlakte.hartelhaven", "Maasvlakte, Hartelhaven", 51.929692, 4.042464),
        new Station("marollegat", "Marollegat", 51.478570, 4.192460, 290, 320, 350, 380),
        new Station("moerdijk", "Moerdijk", 51.712000, 4.615000, 0, 180, 210, 235),
        new Station("nieuwestatenzijl.dollard", "Nieuwe Statenzijl, Dollard", 53.231562, 7.207423, 300, 345, 440, 540),
        new Station("oosterschelde.11", "Oosterschelde, 11", 51.643290, 3.480331, 0, 270, 0, 0),
        new Station("oosterschelde.13", "Oosterschelde, 13", 51.733324, 3.554848),
        new Station("oosterschelde.14", "Oosterschelde, 14", 51.720117, 3.676908, 240, 270, 0, 0),
        new Station("oosterschelde.15", "Oosterschelde, 15", 51.582828, 3.471022),
        new Station("oosterschelde.4", "Oosterschelde, 4", 51.655140, 3.693420, 250, 270, 0, 0),
        new Station("oosterschelde.roompotsluis.binnen", "Oosterschelde Roompotsluis binnen", 51.618000, 3.688000),
        new Station("oosterschelde.roompotsluis.buiten", "Oosterschelde Roompotsluis buiten", 51.619000, 3.680000, 250, 270, 300, 400),
        new Station("rilland.bath", "Rilland, Bath", 51.398780, 4.210140, 390, 405, 470, 535),
        new Station("rotterdam.nieuwemaas.boerengat", "Rotterdam, Nieuwe Maas, Boerengat", 51.918400, 4.500300, 200, 220, 290, 325),
        new Station("scheveningen", "Scheveningen", 52.099035, 4.263563, 190, 210, 280, 350),
        new Station("schiermonnikoog.waddenzee", "Schiermonnikoog, Waddenzee", 53.468937, 6.202908, 230, 250, 320, 390),
        new Station("schoonhoven", "Schoonhoven", 51.942000, 4.850000, 200, 220, 300, 370),
        new Station("stavenisse", "Stavenisse", 51.598000, 4.004000, 270, 300, 330, 370),
        new Station("stellendam.buitenhaven", "Stellendam, buitenhaven", 51.827028, 4.033445, 270, 300, 345, 410),
        new Station("terneuzen", "Terneuzen", 51.336212, 3.819812, 330, 350, 400, 460),
        new Station("terschelling.noordzee", "Terschelling, Noordzee", 53.442486, 5.333033, 190, 205, 255, 315),
        new Station("terschelling.west", "Terschelling, west", 53.363045, 5.220026, 200, 220, 280, 340),
        new Station("texel.noordzee", "Texel, Noordzee", 53.120612, 4.733193, 180, 210, 260, 315),
        new Station("texel.oudeschild", "Texel, Oudeschild", 53.038835, 4.850192, 195, 205, 270, 345),
        new Station("vlaardingen", "Vlaardingen", 51.899639, 4.349048, 190, 220, 280, 310),
        new Station("vlaktevanderaan", "Vlakte van de Raan", 51.503721, 3.242164, 270, 295, 0, 0),
        new Station("vlieland.haven", "Vlieland, haven", 53.296127, 5.091456, 200, 215, 275, 335),
        new Station("vlissingen", "Vlissingen", 51.442000, 3.600000, 309, 330, 370, 410),
        new Station("werkendam.nieuwemerwede", "Werkendam, Nieuwe Merwede", 51.806041, 4.876824, 170, 200, 250, 300),
        new Station("westkapelle", "Westkapelle", 51.521448, 3.440031, 290, 310, 350, 400),
        new Station("wierumergronden", "Wierumergronden", 53.515827, 5.958261, 200, 215, 275, 335),
        new Station("willemstad.hollandschdiep", "Willemstad, Hollandsch Diep", 51.696401, 4.406890, 0, 175, 200, 225),
        new Station("yerseke", "Yerseke", 51.506154, 4.075130, 290, 310, 340, 370),
    };

    private Stations() {}

    public static Station find(String code) {
        if (code == null) return null;
        for (Station s : ALL) if (s.code.equals(code)) return s;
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

    public static Station nearest(double lat, double lon) {
        Station best = null;
        double bestDist = Double.MAX_VALUE;
        for (Station s : ALL) {
            double d = distanceKm(lat, lon, s);
            if (d < bestDist) {
                bestDist = d;
                best = s;
            }
        }
        return best;
    }
}
