package io.github.docnl.waterstand;

/** Kleuren van het ontwerp van het ronde scherm (zie ui.cpp van de firmware). */
final class Theme {
    static final int BG = 0xFF061018, TEXT = 0xFFEAF2F6, STN = 0xFF9FB2C0, DIM = 0xFF6F8494, LEG = 0xFFC8D6DF;
    static final int WARN = 0xFFF6C04F, ERR = 0xFFFF7A6B, UP = 0xFF5EE0A0, DOWN = 0xFF7CC8FF;
    static final int MEAS = 0xFF38BDF8, FCST = 0xFFFF7A59, ASTRO = 0xFF8A9AA8;
    static final int GRID = 0xFF162A38, ZERO = 0xFF3A5466, BTN = 0xFF13293A, BTN_PR = 0xFF1E4560, DONE = 0xFF0A6E9C;
    static final int GEAR = 0xFF8FA6B6, MOON_LIT = 0xFFF2E8C9, MOON_DARK = 0xFF22313B;

    /** Klassen van Rijkswaterstaat: licht verhoogd, verhoogd, hoogwater, extreem. */
    static String[] classNames() {
        return new String[] {L.t("Licht verhoogd"), L.t("Verhoogde waterstand"), L.t("Hoogwater"), L.t("Extreem hoogwater")};
    }
    static final int[] CLASS_COLORS = {0xFFF6C04F, 0xFFFF9F43, 0xFFFF7A6B, 0xFFFF5A5A};

    /** Verlaagde waterstand (onder de ondergrens). */
    static final int LOW = 0xFFC084FC;

    private Theme() {}
}
