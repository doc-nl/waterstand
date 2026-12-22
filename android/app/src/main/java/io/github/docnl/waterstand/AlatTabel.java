package io.github.docnl.waterstand;

import java.util.HashMap;

/**
 * NAP boven ALAT in cm voor 77 meetpunten aan zee, in de Waddenzee, de Zeeuwse
 * wateren, de Nieuwe Waterweg en op de getijrivieren. Bron: Dienst der Hydrografie, NLLAT2018 (publiek domein).
 * Automatisch gegenereerd door ios/tools/genereer_alat.py. Niet met de hand aanpassen.
 */
final class AlatTabel {
    private AlatTabel() {}

    static HashMap<String, Integer> tabel() {
        HashMap<String, Integer> t = new HashMap<>(154);
        t.put("ameland.nes", 170);
        t.put("borssele", 261);
        t.put("botlek.geulhaven", 78);
        t.put("breskens.handelshaven", 253);
        t.put("brouwersdam.brouwershavensegat.2", 157);
        t.put("brouwersdam.brouwershavensegat.8", 161);
        t.put("brouwersdam.spui.buiten.schuif2", 150);
        t.put("brouwershavensche.gat.08", 161);
        t.put("bruinisse.krammersluis.oosterschelde.2", 193);
        t.put("cadzand.1", 252);
        t.put("dantziggat.pietscheveplaat.zuid", 172);
        t.put("delfzijl", 217);
        t.put("denhelder.marsdiep", 126);
        t.put("denhelder.veersteiger", 122);
        t.put("denoever.waddenzee.voorhaven", 111);
        t.put("dordrecht.oudemaas.benedenmerwede", 6);
        t.put("eemshaven.haven", 195);
        t.put("europoort.hartelbrug", 78);
        t.put("hansweert", 282);
        t.put("haringvliet.10", 129);
        t.put("harlingen.waddenzee", 140);
        t.put("heinenoord.goidschalxoord", 34);
        t.put("hoekvanholland", 92);
        t.put("holwerd.vaargeul", 170);
        t.put("huibertgat", 167);
        t.put("ijgeul.1", 104);
        t.put("ijmuiden.buitenhaven", 101);
        t.put("ijmuiden.noordersluis.west", 102);
        t.put("kats.zandkreeksluis", 182);
        t.put("kloosterzande.baalhoek", 295);
        t.put("kornwerderzand.waddenzee.buitenhaven", 127);
        t.put("krimpenaandeijssel.hollandscheijssel", 43);
        t.put("krimpenaandelek.lek", 40);
        t.put("lauwersoog.waddenzee", 170);
        t.put("maassluis", 83);
        t.put("maasvlakte.amaliahaven", 99);
        t.put("maasvlakte.europahaven", 99);
        t.put("maasvlakte.hartelhaven", 96);
        t.put("marollegat", 208);
        t.put("nieuwestatenzijl.dollard", 231);
        t.put("oosterschelde.11", 193);
        t.put("oosterschelde.13", 168);
        t.put("oosterschelde.14", 168);
        t.put("oosterschelde.15", 204);
        t.put("oosterschelde.4", 182);
        t.put("oosterschelde.roompotsluis.binnen", 155);
        t.put("oosterschelde.roompotsluis.buiten", 189);
        t.put("ossenisse", 280);
        t.put("rilland.bath", 299);
        t.put("rilland.bathsespuisluis.buiten", 301);
        t.put("rotterdam.ijzerwerkerkade", 61);
        t.put("rotterdam.nieuwemaas.boerengat", 67);
        t.put("schaarvandenoord", 298);
        t.put("scheveningen", 100);
        t.put("schiermonnikoog.waddenzee", 170);
        t.put("schoonhoven", 30);
        t.put("sintannaland.havensteiger", 190);
        t.put("spijkenisse.oudemaas", 65);
        t.put("stavenisse", 181);
        t.put("stellendam.buitenhaven", 125);
        t.put("termunterzijl.waddenzee", 221);
        t.put("terneuzen", 269);
        t.put("terneuzen.westsluis.buiten", 269);
        t.put("terschelling.noordzee", 157);
        t.put("terschelling.west", 151);
        t.put("texel.noordzee", 142);
        t.put("texel.oudeschild", 118);
        t.put("tholen.bergsediepsluis.buiten", 204);
        t.put("uithuizerwad", 188);
        t.put("vlaardingen", 76);
        t.put("vlaktevanderaan", 228);
        t.put("vlieland.haven", 149);
        t.put("vlissingen", 253);
        t.put("walsoorden", 289);
        t.put("westkapelle", 228);
        t.put("wierumergronden", 156);
        t.put("yerseke", 200);
        return t;
    }
}
