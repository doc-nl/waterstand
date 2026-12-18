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

    static String clock(long t) {
        Calendar c = Calendar.getInstance();
        c.setTimeInMillis(t * 1000L);
        return String.format(Locale.ROOT, "%02d:%02d", c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE));
    }

    /** Afstand met het decimaalteken van de taal: "1,5" (of "1.5") of "22". */
    static String km(double km) {
        return L.decimaal(km < 10 ? "%.1f" : "%.0f", km);
    }

    /** Afgekorte weekdag, zondag eerst. */
    static String[] days() {
        return L.engels() ? new String[] {"Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"}
                : new String[] {"zo", "ma", "di", "wo", "do", "vr", "za"};
    }

    /** Afgekorte maand, januari eerst. */
    static String[] months() {
        return L.engels() ? new String[] {"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"}
                : new String[] {"jan", "feb", "mrt", "apr", "mei", "jun", "jul", "aug", "sep", "okt", "nov", "dec"};
    }

    /** "vr 18 dec 01:30": weekdag, datum en tijd in de eigen tijdzone. */
    static String dateClock(long t) {
        java.util.Calendar c = java.util.Calendar.getInstance();
        c.setTimeInMillis(t * 1000L);
        return days()[c.get(java.util.Calendar.DAY_OF_WEEK) - 1] + " " + c.get(java.util.Calendar.DAY_OF_MONTH) + " "
                + months()[c.get(java.util.Calendar.MONTH)] + " " + clock(t);
    }

    /** Melding bij oude data: datum en tijd van de meting en hoe oud, in minuten, uren of dagen. */
    static String staleData(long t, long ageMin) {
        if (ageMin >= 48 * 60) return L.t("Data van {0} · {1} dagen oud", dateClock(t), ageMin / 1440);
        if (ageMin >= 120) return L.t("Data van {0} · {1} uur oud", dateClock(t), ageMin / 60);
        return L.t("Data van {0} · {1} min oud", dateClock(t), ageMin);
    }

    /** "−12 uur", "+1,5 dag", "+2 dagen", "nu": tijd ten opzichte van nu voor de randen. */
    public static String reach(float hours) {
        int h = Math.round(hours);
        if (h == 0) return L.t("nu");
        String sign = h < 0 ? Format.MINUS : "+";
        if (Math.abs(h) < 24) return sign + L.t("{0} uur", Math.abs(h));
        int a = Math.abs(Math.round(hours * 10 / 24));  // dagen in tienden
        if (a % 10 == 0) return sign + (a == 10 ? L.t("1 dag") : L.t("{0} dagen", a / 10));
        return sign + L.t("{0} dag", (a / 10) + "" + L.komma() + (a % 10));
    }
}
