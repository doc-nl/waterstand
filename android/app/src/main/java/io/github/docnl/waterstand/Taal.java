package io.github.docnl.waterstand;

import android.content.Context;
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

    /** Talen van het toestel, de voorkeurstaal eerst. */
    static String[] toestelTalen() {
        LocaleList l = Resources.getSystem().getConfiguration().getLocales();
        String[] r = new String[l.size()];
        for (int i = 0; i < r.length; i++) r[i] = l.get(i).getLanguage();
        return r;
    }
}
