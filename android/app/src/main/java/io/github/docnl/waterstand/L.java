package io.github.docnl.waterstand;

import java.util.HashMap;
import java.util.Locale;

/**
 * Taal van de app. Alle teksten staan in de code in het Nederlands; {@code L.t(tekst)} zoekt de
 * vertaling op in de tabel van de gekozen taal (TaalEN.java, gemaakt door tools/vertalingen.py uit
 * vertalingen/en.txt). Ontbreekt een vertaling, dan blijft het Nederlands.
 *
 * <p>Zonder Android-klassen, zodat de tests op de pc er ook mee werken; de koppeling met de
 * instellingen en het toestel staat in Taal.java.
 *
 * <p>Een taal toevoegen (bijvoorbeeld Duits): code en naam in {@link #CODES} en {@link #NAMEN},
 * de tabel in {@link #tabel(String)}, vertalingen/de.txt maken en tools/vertalingen.py draaien.
 */
final class L {
    private L() {}

    /** Instelling in de voorkeuren: "auto" (volgt het toestel) of de code van een taal. */
    static final String PREF = "taal";
    /** De talen van de app, in de volgorde van de keuzelijst (na "Auto"). */
    static final String[] CODES = {"nl", "en"};
    static final String[] NAMEN = {"Nederlands", "English"};

    /** De taal die nu geldt. Standaard Nederlands (zo blijven de tests in het Nederlands). */
    static String huidig = "nl";
    private static HashMap<String, String> tabel;

    private static HashMap<String, String> tabel(String code) {
        if ("en".equals(code)) return TaalEN.tabel();
        return null;
    }

    /** Zet een taal van {@link #CODES}. */
    static void zet(String code) {
        if (index(code) < 0) code = "en";
        if (!code.equals(huidig) || (tabel == null && !"nl".equals(code))) {
            huidig = code;
            tabel = tabel(code);
        }
    }

    /** Zet de taal: een vaste code, of bij "auto" de eerste taal van het toestel die de app kent. */
    static void zet(String pref, String[] toestelTalen) {
        zet(index(pref) >= 0 ? pref : toestel(toestelTalen));
    }

    /** De eerste van de talen van het toestel die de app kent, anders Engels. */
    static String toestel(String[] toestelTalen) {
        for (String lang : toestelTalen) if (index(lang) >= 0) return lang;
        return "en";
    }

    static int index(String code) {
        for (int i = 0; i < CODES.length; i++) if (CODES[i].equals(code)) return i;
        return -1;
    }

    static String naam(String code) {
        int i = index(code);
        return i >= 0 ? NAMEN[i] : code;
    }

    static boolean engels() {
        return "en".equals(huidig);
    }

    /** Voor datums en getallen. */
    static Locale locale() {
        return engels() ? Locale.UK : new Locale("nl", "NL");
    }

    /** Decimaalteken van de taal: komma (Nederlands) of punt (Engels). */
    static char komma() {
        return engels() ? '.' : ',';
    }

    /** Getal opgemaakt met {@code fmt} (bijv. "%.1f") en het decimaalteken van de taal. */
    static String decimaal(String fmt, double v) {
        return String.format(Locale.ROOT, fmt, v).replace('.', komma());
    }

    /** Vertaling van een Nederlandse tekst; {0}, {1} … worden vervangen door de argumenten. */
    static String t(String nl, Object... args) {
        String s = nl;
        if (tabel != null) {
            String v = tabel.get(nl);
            if (v != null) s = v;
        }
        for (int i = 0; i < args.length; i++) s = s.replace("{" + i + "}", String.valueOf(args[i]));
        return s;
    }
}
