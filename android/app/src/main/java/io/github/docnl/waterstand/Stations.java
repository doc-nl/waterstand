package io.github.docnl.waterstand;

/**
 * Meetpunten van Rijkswaterstaat met een gemeten waterhoogte t.o.v. NAP of, op de Noordzee,
 * t.o.v. gemiddeld zeeniveau (MSL) (323 stuks), met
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
        return DE.equals(land) ? L.t("Duitsland") : BE.equals(land) ? L.t("België") : L.t("Nederland");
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
            return DE.equals(land) ? L.t("cm pegel") : BE.equals(land) ? "cm TAW" : has(M) ? "cm MSL" : "cm NAP";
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
        new Station("a12", "A12 platform", 55.383333, 3.8, A | K | M),
        new Station("aadorp", "Aadorp", 52.3726, 6.6333, 0),
        new Station("aarlerixtel.schabbert.beneden", "Aarle Rixtel, Schabbert, beneden", 51.5212, 5.6534, 0),
        new Station("aarlerixtel.schabbert.boven", "Aarle Rixtel, Schabbert, boven", 51.5205, 5.6542, 0),
        new Station("almen", "Almen", 52.165824, 6.28472, 0),
        new Station("almere.hollandsebrug", "Almere, Hollandse brug", 52.3265, 5.1376, V),
        new Station("ameland.nes", "Ameland, Nes", 53.429766, 5.759448, V | A | T, 230, 245, 310, 380),
        new Station("ameland.westgat", "Ameland Westgat", 53.491639, 5.941194, A | K | M),
        new Station("amerongen.beneden", "Amerongen, beneden", 51.974, 5.404, V),
        new Station("amerongen.boven", "Amerongen, boven", 51.9753, 5.4125, V),
        new Station("amsterdam.schellingwouderbrug", "Amsterdam, Schellingwouderbrug", 52.378673, 4.967545, V),
        new Station("amsterdam.surinamekade", "Amsterdam, Surinamekade", 52.37726, 4.949568, 0),
        new Station("antwerpen", "Antwerpen", 51.228, 4.397, V),
        new Station("arnemuiden.oranjeplaat", "Arnemuiden Oranjeplaat", 51.51661, 3.70014, V),
        new Station("arnhem.nederrijn", "Arnhem, Nederrijn", 51.975408, 5.912023, 0),
        new Station("beekendonk.sluis6.beneden", "Beek en donk, sluis 6, beneden", 51.538, 5.633, 0),
        new Station("beekendonk.sluis6.boven", "Beek en donk, sluis 6, boven", 51.5369, 5.6343, 0),
        new Station("belfeld.boven", "Belfeld, boven", 51.3189, 6.1123, V),
        new Station("bommenede", "Bommenede", 51.738709, 3.974298, V),
        new Station("borssele", "Borssele", 51.410924, 3.735446, V),
        new Station("borsselealpha", "Borssele Windpark Alpha platform", 51.699921, 3.056707, K | M),
        new Station("botlek.geulhaven", "Botlek Geulhaven", 51.891814, 4.312531, A | T),
        new Station("breda", "Breda", 51.59401, 4.77129, 0),
        new Station("breskens.handelshaven", "Breskens, Handelshaven", 51.396709, 3.565798, V),
        new Station("brouwersdam.brouwershavensegat.2", "Brouwersdam Brouwershavense Gat 2", 51.766527, 3.621747, V | A | T, 240, 260, 320, 380),
        new Station("brouwersdam.brouwershavensegat.8", "Brouwersdam Brouwershavense Gat 8", 51.74644, 3.81472, V | A | T),
        new Station("brouwersdam.spui.binnen.schuif6", "Brouwersdam spuisluis binnen schuif6", 51.748217, 3.827374, 0),
        new Station("brouwersdam.spui.buiten.schuif2", "Brouwersdam spuisluis buiten schuif2", 51.748584, 3.82584, 0),
        new Station("brouwershavensche.gat.08", "Brouwershavensche Gat 08", 51.750756, 3.811484, V),
        new Station("bruinisse.krammersluis.oosterschelde.2", "Bruinisse Krammersluis, Oosterschelde", 51.65922, 4.14228, V),
        new Station("buggenum", "Buggenum Hanssumerweerd", 51.22999, 5.99556, V),
        new Station("buitenhuizen", "Buitenhuizen", 52.433277, 4.722711, 0),
        new Station("bunde.kanaal", "Bunde, kanaal", 50.906308, 5.7247, 0),
        new Station("burgum.burgumerdaam.boezem", "Burgum Burgumerdaam boezem", 53.18486, 6.00312, 0),
        new Station("cadzand.1", "Cadzand, 1", 51.390145, 3.368697, V),
        new Station("culemborg", "Culemborg", 51.961, 5.214, V),
        new Station("dalem", "Dalem", 51.822, 5.016527, V | A | T, 200, 240, 375, 485),
        new Station("dalfsen.vechterweerd", "Dalfsen, Vechterweerd", 52.518103, 6.211651, 0),
        new Station("dantziggat.pietscheveplaat.zuid", "Dantziggat Piet Scheveplaat zuid", 53.37974, 5.79487, 0),
        new Station("delden.sluis.beneden", "Delden, sluis, beneden", 52.2457, 6.6754, 0),
        new Station("delden.sluis.boven", "Delden, sluis, boven", 52.2472, 6.6793, 0),
        new Station("delfzijl", "Delfzijl", 53.328, 6.931, V | A | T, 260, 300, 380, 475),
        new Station("delfzijl.oudeeemskanaal.spuisluis", "Delfzijl Oude Eemskanaal Spuisluis", 53.32778, 6.92687, 0),
        new Station("denhelder.marsdiep", "Den Helder, Marsdiep", 52.964359, 4.74499, V | A | T, 170, 190, 260, 345),
        new Station("denhelder.veersteiger", "Den Helder, veersteiger", 52.963274, 4.778047, 0),
        new Station("denoever.ijsselmeer.binnenhaven", "Den Oever, IJsselmeer binnenhaven", 52.930195, 5.047539, V),
        new Station("denoever.waddenzee.voorhaven", "Den Oever, Waddenzee voorhaven", 52.931538, 5.045596, V | A | T),
        new Station("desteeg", "De Steeg", 52.017067, 6.062269, V),
        new Station("deventer", "Deventer", 52.251194, 6.153247, V),
        new Station("dodewaard", "Dodewaard", 51.900512, 5.630518, V),
        new Station("doesburg.ijssel", "Doesburg, IJssel", 52.019532, 6.130488, V),
        new Station("dordrecht.oudemaas.benedenmerwede", "Dordrecht Oude Maas, Beneden Merwede", 51.82, 4.671, V | A | T, 175, 200, 250, 275),
        new Station("driel.beneden", "Driel, beneden", 51.962992, 5.802606, V),
        new Station("driel.boven", "Driel, boven", 51.96584, 5.810635, V),
        new Station("dronten.reevesluis.drontermeer", "Dronten Reevesluis zuid", 52.5181, 5.8575, 0),
        new Station("dronten.reevesluis.vossemeer", "Dronten Reevesluis noord", 52.5198, 5.8575, 0),
        new Station("echt.kanaal", "Echt", 51.106626, 5.849302, 0),
        new Station("edam", "Edam", 52.516051, 5.06988, V),
        new Station("eefde.sluis.beneden", "Eefde, sluis, beneden", 52.159061, 6.22836, V),
        new Station("eefde.sluis.boven", "Eefde, sluis, boven", 52.161, 6.238, 0),
        new Station("eemdijk", "Eemdijk", 52.261221, 5.32236, 0),
        new Station("eemshaven.haven", "Eemshaven, haven", 53.448702, 6.828392, V | A | T),
        new Station("eibersburen", "Eibersburen", 53.24225, 6.252968, 0),
        new Station("eijsden.grens", "Eijsden, grens", 50.758, 5.682, V),
        new Station("eisdenmazenhove.maas", "Eisden-Mazenhoven", 50.977611, 5.735972, V),
        new Station("eisdenmazenhove.maesbempdergreend", "Maasbeemder Greend", 50.978472, 5.735139, 0),
        new Station("elburg.elburgerbrug", "Elburg Elburgerbrug", 52.457466, 5.817102, 0),
        new Station("elsloo.maas", "Elsloo", 50.957736, 5.755318, V),
        new Station("epen.geul.cottessen", "Epen Geul Cottessen", 50.758151, 5.934304, 0),
        new Station("erp.sluis5.beneden", "Erp, sluis 5, beneden", 51.577442, 5.586153, 0),
        new Station("erp.sluis5.boven", "Erp, sluis 5, boven", 51.576461, 5.587317, 0),
        new Station("europlatform", "Europlatform", 51.99781, 3.275071, A | K | M),
        new Station("europoort.hartelbrug", "Europoort, Hartelbrug", 51.86635, 4.307781, A | T),
        new Station("f3", "F3 platform", 54.853199, 4.726133, A | K | M),
        new Station("genemuiden", "Genemuiden", 52.633395, 6.033154, 0),
        new Station("gennep", "Gennep", 51.697, 5.9574, V),
        new Station("goeree.lichteiland", "Goeree, lichteiland", 51.925034, 3.668416, A | K | M),
        new Station("gouda.hollandscheijssel", "Gouda Hollandsche IJssel", 52.00658, 4.71972, V | A | T, 210, 230, 250, 285),
        new Station("grave.beneden", "Grave, beneden", 51.775, 5.72, V),
        new Station("grave.boven", "Grave, boven", 51.761, 5.743, V),
        new Station("grijpskerk.gaarkeuken.oost", "Grijpskerk Gaarkeuken oost", 53.24909, 6.317575, 0),
        new Station("grijpskerk.gaarkeuken.west", "Grijpskerk Gaarkeuken west", 53.247767, 6.305834, 0),
        new Station("groningen", "Groningen", 53.228119, 6.591879, 0),
        new Station("hagestein.beneden", "Hagestein, beneden", 51.993, 5.1315, V | A | T, 250, 300, 400, 555),
        new Station("hagestein.boven", "Hagestein, boven", 51.9895, 5.1352, V),
        new Station("haghorst.sluis4.beneden", "Haghorst, sluis 4, beneden", 51.498158, 5.206136, 0),
        new Station("haghorst.sluis4.boven", "Haghorst, sluis 4, boven", 51.498219, 5.207719, 0),
        new Station("haghorst.sluis4.schuif1", "Haghorst, sluis 4, schuif1", 51.497942, 5.207447, 0),
        new Station("hank.bergschemaas", "Keizersveer", 51.7191, 4.894, V | A | T, 140, 190, 235, 260),
        new Station("hansweert", "Hansweert", 51.44567, 3.99744, V | A | T, 340, 360, 415, 480),
        new Station("haringvliet.10", "Haringvliet, punt 10", 51.862779, 3.860561, V | A | T, 220, 240, 0, 0),
        new Station("harlingen.waddenzee", "Harlingen, Waddenzee", 53.175634, 5.409342, V | A | T, 240, 270, 330, 390),
        new Station("hasselt.zwartewater", "Hasselt, Zwarte Water", 52.564026, 6.101306, V),
        new Station("heel.kanaal", "Heel boven", 51.1743, 5.918, V),
        new Station("heel.maas", "Heel beneden", 51.1765, 5.9195, V),
        new Station("heesbeen", "Heesbeen", 51.735848, 5.124738, V | A | T, 210, 230, 300, 410),
        new Station("heinenoord.goidschalxoord", "Heinenoord, Goidschalxoord", 51.830298, 4.451622, V | A | T, 180, 200, 230, 260),
        new Station("hellevoetsluis", "Hellevoetsluis", 51.819724, 4.128239, V | A | T, 130, 151, 191, 221),
        new Station("helmond.aflaat.boven", "Helmond, aflaat, boven", 51.499374, 5.673257, 0),
        new Station("helmond.sluis.aflaat1", "Helmond, sluis, aflaat 1", 51.46883, 5.69194, 0),
        new Station("helmond.sluis.boven", "Helmond, sluis, boven", 51.44851, 5.693609, 0),
        new Station("hengelo.koppelleiding", "Hengelo, Koppelleiding", 52.246826, 6.801732, 0),
        new Station("hengelo.sluis.beneden", "Hengelo, sluis, beneden", 52.2464, 6.802, 0),
        new Station("hengelo.sluis.boven", "Hengelo, sluis, boven", 52.2459, 6.8064, 0),
        new Station("herenlaak", "Maaseik Herenlaak", 51.101167, 5.81875, 0),
        new Station("hoekvanholland", "Hoek van Holland", 51.976899, 4.119827, V | A | T, 200, 220, 280, 365),
        new Station("hollandsekust.noord.alpha", "Hollandse Kust Noord Alpha", 52.69777, 4.2935, K | M),
        new Station("hollandsekust.zuid.alpha", "Hollandse Kust Zuid platform Alpha", 52.232547, 4.19569, K | M),
        new Station("holtheme.vecht", "Holtheme Vecht", 52.620833, 6.698485, 0),
        new Station("holwerd.vaargeul", "Holwerd vaargeul", 53.39828, 5.882389, 0),
        new Station("huibertgat", "Huibertgat", 53.57375, 6.398433, V | A | T, 195, 220, 270, 330),
        new Station("huissen.nederrijn", "Huissen, Nederrijn", 51.933324, 5.962108, V),
        new Station("ijgeul.1", "IJGeul, 1", 52.463943, 4.517596, A | T),
        new Station("ijmuiden.buitenhaven", "IJmuiden, buitenhaven", 52.463, 4.555, V | A | T, 180, 200, 280, 340),
        new Station("ijmuiden.noordersluis.oost", "IJmuiden, noordersluis, oost", 52.4672, 4.614, 0),
        new Station("ijmuiden.noordersluis.west", "IJmuiden, noordersluis, west", 52.4678, 4.604, V | T, 180, 200, 280, 345),
        new Station("j6", "J6 platform", 53.816632, 2.95001, A | K | M),
        new Station("k13a", "K13a platform", 53.217016, 3.218922, A | K | M),
        new Station("k14", "K14 platform", 53.266667, 3.633333, A | K | M),
        new Station("kadoelen.zwanediep", "Kadoelen, Zwanediep", 52.658243, 5.981641, V),
        new Station("kampen.ijssel", "Kampen, IJssel", 52.552, 5.9264, V),
        new Station("kampen.keteldiep", "Kampen, Keteldiep", 52.5816, 5.8467, V),
        new Station("kamperland.schotsman", "Kamperland, Schotsman", 51.581616, 3.643279, 0),
        new Station("kats.zandkreeksluis", "Kats, Zandkreeksluis", 51.543947, 3.865418, V | A | T),
        new Station("kats.zandkreeksluis.kolk1", "Kast Zanskreeksluis kolk1", 51.543685, 3.862662, 0),
        new Station("ketelhaven.ketelmeer", "Ketelhaven, Ketelmeer", 52.5825, 5.7627, V),
        new Station("kloosterzande.baalhoek", "Kloosterzande, Baalhoek", 51.366086, 4.10258, V | A | T, 370, 390, 0, 0),
        new Station("kornwerderzand.ijsselmeer.binnenhaven", "Kornwerderzand, IJsselmeer binnenhaven", 53.06835, 5.337321, V),
        new Station("kornwerderzand.waddenzee.buitenhaven", "Kornwerderzand Waddenzee buitenhaven", 53.07459, 5.334757, V | A | T),
        new Station("krabbersgat.ijsselmeer", "Krabbersgat, IJsselmeer", 52.694, 5.284, V),
        new Station("krabbersgat.markermeer", "Krabbersgat, Markermeer", 52.691226, 5.279974, V),
        new Station("kralendijk.plazabeachterminal", "Kralendijk (Bonaire), Plazabeach Terminal", 12.149638, -68.277813, K | M),
        new Station("krimpenaandeijssel.hollandscheijssel", "Krimpen aan de IJssel, Hollandsche IJssel", 51.9165, 4.579, V | A | T, 180, 200, 260, 310),
        new Station("krimpenaandelek.lek", "Krimpen aan de Lek, Lek", 51.890722, 4.628906, V | A | T, 210, 230, 280, 310),
        new Station("l9", "L9 platform", 53.616667, 4.966667, A | K | M),
        new Station("lanaken", "Lanaken-Smeermaas", 50.889528, 5.683083, V),
        new Station("lauwersoog.waddenzee", "Lauwersoog, Waddenzee", 53.408334, 6.196046, V | A | T, 230, 250, 340, 400),
        new Station("lelystad.houtribsluis.noord", "Lelystad, Houtribsluis, noord", 52.531, 5.435, V),
        new Station("lelystad.houtribsluis.zuid", "Lelystad, Houtribsluis, zuid", 52.526351, 5.433916, V),
        new Station("lemmer.ijsselmeer", "Lemmer, IJsselmeer", 52.838, 5.71, V),
        new Station("lemmer.ijsselmeer.woudagemaal", "Lemmer IJsselmeer Woudagemaal", 52.8461, 5.67997, 0),
        new Station("lemmer.woudagemaal.stroomkanaal", "Lemmer stroomkanaal Woudagemaal", 52.84705, 5.6802, 0),
        new Station("lierop.sluis10.beneden", "Lierop, sluis 10, beneden", 51.416914, 5.701031, 0),
        new Station("lierop.sluis10.boven", "Lierop, sluis 10, boven", 51.415639, 5.713889, 0),
        new Station("lierop.sluis9.boven", "Lierop ZuidWillemsvaart Sluis 9 boven", 51.447698, 5.684527, 0),
        new Station("linne.stuw.beneden", "Linne beneden", 51.160525, 5.942617, V),
        new Station("lith.beneden", "Lith beneden", 51.810386, 5.432911, V | A | T),
        new Station("lith.boven", "Lith, boven", 51.81, 5.455, V),
        new Station("lixhebiefaval", "Lixhe Bief Aval", 50.759639, 5.680889, 0),
        new Station("lobith.bovenrijn.haven", "Lobith, Bovenrijn, haven", 51.857505, 6.083651, 0),
        new Station("lobith.bovenrijn.tolkamer", "Lobith, Bovenrijn, Tolkamer", 51.8495, 6.1024, V),
        new Station("maarssen.kanaal", "Maarssen, kanaal", 52.133807, 5.039151, 0),
        new Station("maaseik", "Maaseik", 51.094527, 5.801669, V),
        new Station("maassluis", "Maassluis", 51.917507, 4.249788, V | A | T, 190, 210, 280, 310),
        new Station("maastricht.borgharen.julianakanaal", "Maastricht, Borgharen, Julianakanaal", 50.869, 5.6995, V),
        new Station("maastricht.borgharen.maas.beneden", "Borgharen Dorp", 50.8724, 5.691, V),
        new Station("maastricht.sintpieter", "Sint Pieter Noord", 50.830294, 5.69732, V),
        new Station("maastricht.sintpieter.zuid", "Maastricht Sint Pieter zuid", 50.8279, 5.6977, 0),
        new Station("maasvlakte.amaliahaven", "Maasvlakte Amaliahaven", 51.96219, 3.99496, A | T),
        new Station("maasvlakte.europahaven", "Maasvlakte Europahaven", 51.962167, 4.029139, V),
        new Station("maasvlakte.hartelhaven", "Maasvlakte, Hartelhaven", 51.929692, 4.042464, V | A | T),
        new Station("malden.maaswaalkanaal.inlaatteersesluispolder", "Malden Maaswaalkanaal Inlaat Teersesluispolder", 51.78926, 5.83495, 0),
        new Station("markelo", "Markelo", 52.198063, 6.511601, 0),
        new Station("markermeer.midden", "Markermeer, midden", 52.5317, 5.23124, 0),
        new Station("markermeer.trintelzand", "Markermeer Trintelzand", 52.62412, 5.37297, 0),
        new Station("marollegat", "Marollegat", 51.47857, 4.19246, V | A | T, 290, 320, 350, 380),
        new Station("maurik.mauriksewetering", "Maurik Mauriksewetering", 51.94173, 5.38961, 0),
        new Station("meeswijk", "Meeswijk veer", 51.006474, 5.766474, V),
        new Station("megen.maas", "Megen Dorp", 51.827827, 5.563091, V),
        new Station("meijel.kanaal.beneden", "Meijel Stuw Katsberg beneden", 51.326559, 5.902689, 0),
        new Station("meijel.kanaal.boven", "Meijel Stuw Katsberg boven", 51.3262, 5.9024, 0),
        new Station("meppel.hoofdvaart", "Meppel, hoofdvaart", 52.702059, 6.185111, 0),
        new Station("millingenaanderijn.pannerdensekop", "Millingen a/d Rijn Pannerdense Kop", 51.872, 6.0417, V),
        new Station("moerdijk", "Moerdijk", 51.712, 4.615, V | A | T, 0, 180, 210, 235),
        new Station("mook", "Mook", 51.758, 5.8645, V),
        new Station("nederweert.sluis15.boven", "Nederweert, sluis 15, boven", 51.2728, 5.7497, 0),
        new Station("nederweert.sluis15.voedingskanaal", "Nederweert, sluis 15, voedingskanaal", 51.27268, 5.7516, 0),
        new Station("nederweerteind.noordervaart", "Nederweert-Eind", 51.28051, 5.77045, 0),
        new Station("neer", "Neer", 51.2604, 6.0055, V),
        new Station("negenoord.oost", "Negenoord", 51.030139, 5.759722, V),
        new Station("negenoord.west", "Negenoord, west", 51.029639, 5.759194, 0),
        new Station("nieuwegein.doorslag", "Nieuwegein, Doorslag", 52.0323, 5.089851, 0),
        new Station("nieuwegein.lekkanaal", "Nieuwegein, lekkanaal", 52.022729, 5.113007, 0),
        new Station("nieuwestatenzijl.dollard", "Nieuwe Statenzijl, Dollard", 53.231562, 7.207423, V | A | T, 300, 345, 440, 540),
        new Station("nieuwvossemeer", "Nieuw-Vossemeer", 51.585164, 4.201333, V),
        new Station("nijkerk.nijkerkernauw", "Nijkerk, Nijkerkernauw", 52.261739, 5.470182, V),
        new Station("nijkerk.nuldernauw", "Nijkerk, Nuldernauw", 52.262814, 5.475311, 0),
        new Station("nijmegen.maaswaalkanaal.inlaatlandsweijer", "Nijmegen Maaswaalkanaal Inlaat Landsweijer", 51.82919, 5.80625, 0),
        new Station("nijmegen.maaswaalkanaal.inlaatweurt", "Nijmegen Maaswaalkanaal Inlaat Weurt", 51.84111, 5.81146, 0),
        new Station("nijmegen.waal", "Nijmegen, Waal", 51.853, 5.854, V),
        new Station("olst", "Olst", 52.34201, 6.10448, V),
        new Station("ommen.ommerkanaal", "Ommen, Ommerkanaal", 52.523367, 6.402053, 0),
        new Station("ommen.vecht", "Ommen, Vecht", 52.517096, 6.421919, 0),
        new Station("oosterhout.marksluis.beneden", "Oosterhout, Marksluis, beneden", 51.647889, 4.830861, 0),
        new Station("oosterhout.marksluis.boven", "Oosterhout, Marksluis, boven", 51.648139, 4.833494, 0),
        new Station("oosterhout.sluis1.boven", "Oosterhout, sluis 1, boven", 51.643, 4.83975, 0),
        new Station("oosterhout.sluis1.spuikanaal", "Oosterhout, sluis 1, spuikanaal", 51.644, 4.8393, 0),
        new Station("oosterschelde.11", "Oosterschelde, 11", 51.64329, 3.480331, V | A | T, 0, 270, 0, 0),
        new Station("oosterschelde.13", "Oosterschelde, 13", 51.733324, 3.554848, V | A | T),
        new Station("oosterschelde.14", "Oosterschelde, 14", 51.720117, 3.676908, V | A | T, 240, 270, 0, 0),
        new Station("oosterschelde.15", "Oosterschelde, 15", 51.582828, 3.471022, V | A | T),
        new Station("oosterschelde.4", "Oosterschelde, 4", 51.65514, 3.69342, V | A | T, 250, 270, 0, 0),
        new Station("oosterschelde.roompotsluis.binnen", "Oosterschelde Roompotsluis binnen", 51.618, 3.688, V | A | T),
        new Station("oosterschelde.roompotsluis.buiten", "Oosterschelde Roompotsluis buiten", 51.619, 3.68, V | A | T, 250, 270, 300, 400),
        new Station("ossenisse", "Ossenisse", 51.407884, 3.966769, A | T),
        new Station("panheel.sluis.boven", "Panheel boven", 51.176126, 5.856013, 0),
        new Station("pannerden.regelwerk.beneden", "Pannerden, regelwerk, beneden", 51.888635, 6.029691, 0),
        new Station("pannerden.regelwerk.boven", "Pannerden, regelwerk, boven", 51.888013, 6.030013, 0),
        new Station("ramspolbrug.ramsdiep", "Ramspolbrug, Ramsdiep", 52.612666, 5.841944, V),
        new Station("ramspolkering.ketelmeer", "Ramspolkering Ketelmeerzijde", 52.610468, 5.840814, 0),
        new Station("rhenen.grebbeberg", "Rhenen Grebbeberg", 51.949389, 5.589806, V),
        new Station("rijswijk.betuwepand", "Rijswijk, Betuwepand", 51.950645, 5.368877, 0),
        new Station("rijswijk.drielandenpunt", "Rijswijk Drielandenpunt", 51.95187, 5.35958, 0),
        new Station("rilland.antwerpskanaalpand", "Rilland, Antwerps kanaalpand", 51.405709, 4.237887, 0),
        new Station("rilland.bath", "Rilland, Bath", 51.39878, 4.21014, V | A | T, 390, 405, 470, 535),
        new Station("rilland.bathsebrug", "Rilland, Bathsebrug", 51.42503, 4.231181, 0),
        new Station("rilland.bathsespuisluis.binnen", "Rilland Bathse spuisluis binnen", 51.393198, 4.235008, 0),
        new Station("rilland.bathsespuisluis.buiten", "Rilland Bathse spuisluis buiten", 51.39283, 4.234155, 0),
        new Station("roermond.boven", "Roermond, boven", 51.2005, 5.9815, V),
        new Station("roggebotsluis.roggebotbrug", "Roggebotbrug", 52.544228, 5.85604, 0),
        new Station("rosmalen.hinthamsluis.beneden", "Rosmalen Hinthamsluis beneden", 51.700277, 5.358111, 0),
        new Station("rosmalen.hinthamsluis.boven", "Rosmalen Hinthamsluis boven", 51.697111, 5.359194, 0),
        new Station("rotem", "Rotem", 51.0506, 5.771, V),
        new Station("rotterdam.ijzerwerkerkade", "Rotterdam IJzerwerkerkade", 51.89947, 4.51838, 0),
        new Station("rotterdam.nieuwemaas.boerengat", "Rotterdam, Nieuwe Maas, Boerengat", 51.9184, 4.5003, V | A | T, 200, 220, 290, 325),
        new Station("rotterdamsehoek.ijsselmeer", "Rotterdamsehoek IJsselmeer", 52.748722, 5.552, 0),
        new Station("sambeek.beneden", "Sambeek, beneden", 51.6458, 5.972, V),
        new Station("sambeek.boven", "Sambeek, boven", 51.63225, 6.0036, V),
        new Station("sasvangent", "Sas van Gent", 51.230267, 3.807499, 0),
        new Station("schaarvandenoord", "Schaar van de Noord", 51.377868, 4.164992, A | T),
        new Station("scheveningen", "Scheveningen", 52.099035, 4.263563, V | A | T, 190, 210, 280, 350),
        new Station("schiermonnikoog.waddenzee", "Schiermonnikoog, Waddenzee", 53.468937, 6.202908, V | A | T, 230, 250, 320, 390),
        new Station("schijndel.sluis.beneden", "Schijndel, sluis, beneden", 51.648831, 5.442469, 0),
        new Station("schijndel.sluis.boven", "Schijndel, sluis, boven", 51.648347, 5.445819, 0),
        new Station("schijndel.sluis.spuikanaal", "Schijndel, sluis, spuikanaal", 51.648311, 5.443464, 0),
        new Station("schoonhoven", "Schoonhoven", 51.942, 4.85, V | A | T, 200, 220, 300, 370),
        new Station("shertogenbosch.crevecoeur", "'s-Hertogenbosch Crevecoeur", 51.733524, 5.271539, 0),
        new Station("shertogenbosch.empel.kanaal", "Empel, kanaal", 51.738528, 5.333972, 0),
        new Station("shertogenbosch.empel.maas", "Empel beneden", 51.740083, 5.332889, 0),
        new Station("shertogenbosch.engelen", "'s-Hertogenbosch Engelen", 51.73365, 5.273041, 0),
        new Station("shertogenbosch.poeldonk.aa", "'s-Hertogenbosch, Poeldonk, aa", 51.683645, 5.353944, 0),
        new Station("shertogenbosch.poeldonk.zuidwillemsvaart", "'s-Hertogenbosch, Poeldonk, Zuid-Willemsvaart", 51.683, 5.3537, 0),
        new Station("sintannaland.havensteiger", "Sint Annaland, Haven Steiger", 51.603596, 4.109586, V | A | T),
        new Station("slochtersluis.boven", "Slochtersluis", 53.23631, 6.65056, 0),
        new Station("smeermaas.zuidwillemsvaart", "Smeermaas, Zuid-Willemsvaart", 50.874748, 5.678438, 0),
        new Station("someren.sluis11.beneden", "Someren, sluis 11, beneden", 51.39615, 5.7264, 0),
        new Station("someren.sluis11.boven", "Someren, sluis 11, boven", 51.3953, 5.7277, 0),
        new Station("someren.sluis12.beneden", "Someren, sluis 12, beneden", 51.3507, 5.74324, 0),
        new Station("someren.sluis12.boven", "Someren, sluis 12, boven", 51.34945, 5.74345, 0),
        new Station("someren.sluis13", "Someren, sluis 13", 51.3302, 5.7467, 0),
        new Station("someren.sluis13.beneden", "Someren, sluis 13, beneden", 51.3309, 5.7466, 0),
        new Station("someren.sluis13.boven", "Someren, sluis 13, boven", 51.3296, 5.7468, 0),
        new Station("spaanjerd", "Spaanjerd", 51.129778, 5.823639, 0),
        new Station("spijkenisse.oudemaas", "Spijkenisse, Oude Maas", 51.861661, 4.333954, A | T),
        new Station("stavenisse", "Stavenisse", 51.598, 4.004, V | A | T, 270, 300, 330, 370),
        new Station("stavoren.gemaalhoogland.buiten", "Stavoren gemaal Hoogland buiten", 52.87793, 5.36396, 0),
        new Station("stellendam.buitenhaven", "Stellendam, buitenhaven", 51.827028, 4.033445, V | A | T, 270, 300, 345, 410),
        new Station("stevensweert", "Stevensweert", 51.131088, 5.841665, V),
        new Station("steyl", "Belfeld beneden", 51.33536, 6.116676, V),
        new Station("swifterbant.ketelmeer", "Swifterbant, Ketelmeer", 52.6055, 5.6455, V),
        new Station("terherne.beneden", "Terherne beneden", 53.04323, 5.76625, 0),
        new Station("terherne.boven", "Terherne boven", 53.04488, 5.7706, 0),
        new Station("termunterzijl.waddenzee", "Termunterzijl Gemaal Rozema buiten", 53.30188, 7.03824, 0),
        new Station("terneuzen", "Terneuzen", 51.336212, 3.819812, V | A | T, 330, 350, 400, 460),
        new Station("terneuzen.sluiskilbrug", "Terneuzen, Sluiskilbrug", 51.294, 3.8354, 0),
        new Station("terneuzen.westsluis.buiten", "Terneuzen, westsluis, buiten", 51.337472, 3.812564, 0),
        new Station("terschelling.noordzee", "Terschelling, Noordzee", 53.442486, 5.333033, V | A | T, 190, 205, 255, 315),
        new Station("terschelling.west", "Terschelling, west", 53.363045, 5.220026, V | A | T, 200, 220, 280, 340),
        new Station("texel.noordzee", "Texel, Noordzee", 53.120612, 4.733193, V | A | T, 180, 210, 260, 315),
        new Station("texel.oudeschild", "Texel, Oudeschild", 53.038835, 4.850192, V | A | T, 195, 205, 270, 345),
        new Station("tholen.bergsediepsluis.buiten", "Tholen, Bergse Diepsluis, buiten", 51.511335, 4.165743, A | T),
        new Station("tiel.sluis.kanaal", "Tiel Sluis, kanaal", 51.904386, 5.452592, 0),
        new Station("tiel.sluis.waal", "Tiel Sluis, Waal", 51.899, 5.456, V),
        new Station("tilburg.sluis2.beneden", "Tilburg, sluis 2, beneden", 51.59716, 4.9908, 0),
        new Station("tilburg.sluis2.boven", "Tilburg, sluis 2, boven", 51.59645, 4.9924, 0),
        new Station("tilburg.sluis3.beneden", "Tilburg, sluis 3, beneden", 51.582, 5.0324, 0),
        new Station("tilburg.sluis3.boven", "Tilburg, sluis 3, boven", 51.5816, 5.036, 0),
        new Station("uikhoven", "Uikhoven", 50.928834, 5.7321, V),
        new Station("uithuizerwad", "Uithuizerwad", 53.466778, 6.749939, 0),
        new Station("veessen", "Veessen Wapenveld", 52.368033, 6.077656, 0),
        new Station("veghel.sluis4.beneden", "Veghel, sluis 4, beneden", 51.60915, 5.5306, 0),
        new Station("veghel.sluis4.boven", "Veghel, sluis 4, boven", 51.60825, 5.5323, 0),
        new Station("velsenzuid.velsertunnel", "Velsen Zuid Velsertunnel", 52.461534, 4.655179, 0),
        new Station("venlo", "Venlo", 51.367387, 6.159406, V),
        new Station("vlaardingen", "Vlaardingen", 51.899639, 4.349048, V | A | T, 190, 220, 280, 310),
        new Station("vlaktevanderaan", "Vlakte van de Raan", 51.503721, 3.242164, V | A | T, 270, 295, 0, 0),
        new Station("vlieland.haven", "Vlieland, haven", 53.296127, 5.091456, V | A | T, 200, 215, 275, 335),
        new Station("vlissingen", "Vlissingen", 51.442, 3.6, V | A | T, 309, 330, 370, 410),
        new Station("waalwijk", "Waalwijk", 51.71243, 5.07488, 0),
        new Station("walsoorden", "Walsoorden", 51.398427, 4.026206, A | T),
        new Station("weert.lozen", "Weert, Lozen", 51.223141, 5.602491, 0),
        new Station("weert.sluis16.beneden", "Weert, sluis 16, beneden", 51.245947, 5.669381, 0),
        new Station("weert.sluis16.boven", "Weert, sluis 16, boven", 51.245056, 5.666583, 0),
        new Station("weesp.amsterdamrijnkanaal", "Weesp, Amsterdam-Rijnkanaal", 52.316829, 5.018799, 0),
        new Station("well", "Well dorp", 51.54744, 6.09245, V),
        new Station("werkendam.binnenkievitswaard", "Werkendam, Binnen Kievitswaard", 51.792222, 4.830278, 0),
        new Station("werkendam.happenhennip", "Werkendam, Happen Hennip", 51.780722, 4.795944, 0),
        new Station("werkendam.kleinezalm", "Werkendam, Kleine Zalm", 51.761722, 4.821139, 0),
        new Station("werkendam.kooike", "Werkendam, Kooike", 51.783139, 4.862972, 0),
        new Station("werkendam.middelstekievitswaard", "Werkendam, Middelste Kievitswaard", 51.784694, 4.807028, 0),
        new Station("werkendam.nieuwemerwede", "Werkendam, Nieuwe Merwede", 51.806041, 4.876824, V | A | T, 170, 200, 250, 300),
        new Station("werkendam.steenenmuur", "Werkendam, Steenenmuur", 51.765278, 4.839778, 0),
        new Station("werkendam.steurgat", "Werkendam, Steurgat", 51.799139, 4.871389, 0),
        new Station("werkendam.vogelenzang", "Werkendam, Vogelenzang", 51.769167, 4.836139, 0),
        new Station("westervoort.2", "Westervoort, 2", 51.9705, 5.962, V),
        new Station("westervoort.hondsbroekschepleij.ijssel", "Westervoort, Hondsbroeksche Pleij, IJssel", 51.959933, 5.950239, 0),
        new Station("westervoort.ijsselkop", "Westervoort IJsselkop", 51.9507, 5.953, V),
        new Station("westkapelle", "Westkapelle", 51.521448, 3.440031, V | A | T, 290, 310, 350, 400),
        new Station("wierumergronden", "Wierumergronden", 53.515827, 5.958261, V | A | T, 200, 215, 275, 335),
        new Station("wijhe", "Wijhe", 52.387, 6.126917, V),
        new Station("wijkbijduurstede.amsterdamrijnkanaal", "Wijk bij Duurstede, Amsterdam-Rijnkanaal", 51.97479, 5.293258, 0),
        new Station("willemstad.hollandschdiep", "Willemstad, Hollandsch Diep", 51.696401, 4.40689, V | A | T, 0, 175, 200, 225),
        new Station("willemstad.volkerak", "Willemstad, Volkerak", 51.682434, 4.397417, 0),
        new Station("wilsum", "Wilsum", 52.529462, 5.958925, 0),
        new Station("yerseke", "Yerseke", 51.506154, 4.07513, V | A | T, 290, 310, 340, 370),
        new Station("zaltbommel", "Zaltbommel", 51.815154, 5.244645, V),
        new Station("zoelen.beuningengemaal", "Zoelen Beuningengemaal", 51.92096, 5.43391, 0),
        new Station("zuidland.spui", "Zuidland, Spui", 51.804371, 4.287444, 0),
        new Station("zutphen.ijssel", "Zutphen, IJssel", 52.154, 6.182, V),
        new Station("zwartsluis.meppelerdiep", "Zwartsluis, Meppelerdiep", 52.652215, 6.092924, 0),
        new Station("zwartsluis.zwartewater", "Zwartsluis, Zwarte Water", 52.6357, 6.076, V),
        new Station("zwolle.ijssel", "Zwolle, IJssel", 52.5086, 6.053, V),
        new Station("zwolle.zwartewater.kanaal", "Zwolle, Zwarte Water, kanaal", 52.509831, 6.054957, V),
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
