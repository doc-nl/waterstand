package io.github.docnl.waterstand;

import java.util.Calendar;
import java.util.Locale;

/** Opmaak van getallen en tijden zoals op het scherm van de firmware. */
final class Format {
    static final String MINUS = "−";  // echt minteken
    static final String DOT = "·";

    private Format() {}

    /** "+12", "−5" of "0". */
    static String signed(int v) {
        if (v > 0) return "+" + v;
        if (v < 0) return MINUS + (-v);
        return "0";
    }

    /** "−37" of "12" (zonder plusteken, voor het grote getal). */
    static String plain(int v) {
        return v < 0 ? MINUS + (-v) : String.valueOf(v);
    }

    static String clock(long t) {
        Calendar c = Calendar.getInstance();
        c.setTimeInMillis(t * 1000L);
        return String.format(Locale.ROOT, "%02d:%02d", c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE));
    }

    /** Afstand met decimale komma: "1,5" of "22". */
    static String km(double km) {
        return String.format(Locale.ROOT, km < 10 ? "%.1f" : "%.0f", km).replace('.', ',');
    }
}
