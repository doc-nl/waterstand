package io.github.docnl.waterstand;

import android.app.Activity;
import android.content.Context;
import android.content.res.Configuration;
import android.content.res.Resources;
import android.os.LocaleList;

/** Koppelt {@link L} aan de instelling "taal" en de talen van het toestel. */
final class Taal {
    private Taal() {}

    /** Instelling: "auto" of een taalcode uit {@link L#CODES}. */
    static String pref(Context c) {
        return c.getSharedPreferences("waterstand", Context.MODE_PRIVATE).getString(L.PREF, "auto");
    }

    /** Zet de taal volgens de instelling (de app en de widgets delen die). */
    static void pasToe(Context c) {
        L.zet(pref(c), toestelTalen());
    }

    /**
     * Zet de taal van een venster gelijk aan die van de app, zodat TalkBack de teksten met de goede
     * stem voorleest (Android 14 en nieuwer) en systeemonderdelen zoals de datumkiezer in dezelfde
     * taal staan. Alleen nodig als de app een andere taal heeft dan het toestel. Aanroepen in
     * attachBaseContext, met de basiscontext (de activity zelf heeft dan nog geen voorkeuren).
     */
    static void zetVenstertaal(Activity a, Context basis) {
        pasToe(basis);
        String[] talen = toestelTalen();
        if (talen.length > 0 && talen[0].equals(L.huidig)) return;
        Configuration c = new Configuration();
        c.fontScale = 0;  // 0 = niet ingevuld: de lettergrootte van het toestel blijft gelden
        c.setLocales(new LocaleList(L.locale()));
        a.applyOverrideConfiguration(c);
    }

    /** Talen van het toestel, de voorkeurstaal eerst. */
    static String[] toestelTalen() {
        LocaleList l = Resources.getSystem().getConfiguration().getLocales();
        String[] r = new String[l.size()];
        for (int i = 0; i < r.length; i++) r[i] = l.get(i).getLanguage();
        return r;
    }
}
