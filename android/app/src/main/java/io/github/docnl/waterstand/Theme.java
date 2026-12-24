package io.github.docnl.waterstand;

/**
 * Kleuren van het ontwerp van het ronde scherm (zie ui.cpp van de firmware). Tekst haalt minstens
 * 4,5:1 op BG, het paneel en BTN, lijnen en vlakjes met betekenis minstens 3:1. GRID is alleen
 * versiering (de getallen staan ernaast).
 */
final class Theme {
    static final int BG = 0xFF061018, TEXT = 0xFFEAF2F6, STN = 0xFF9FB2C0, DIM = 0xFF8599A8, LEG = 0xFFC8D6DF;
    static final int WARN = 0xFFF6C04F, ERR = 0xFFFF7A6B, UP = 0xFF5EE0A0, DOWN = 0xFF7CC8FF;
    static final int MEAS = 0xFF38BDF8, FCST = 0xFFFF7A59, ASTRO = 0xFF8A9AA8;
    static final int GRID = 0xFF162A38, ZERO = 0xFF547086, BTN = 0xFF13293A, BTN_PR = 0xFF1E4560, DONE = 0xFF0A6E9C;
    static final int GEAR = 0xFF8FA6B6, MOON_LIT = 0xFFF2E8C9, MOON_DARK = 0xFF22313B;

    /** Klassen van Rijkswaterstaat: licht verhoogd, verhoogd, hoogwater, extreem. */
    static String[] classNames() {
        return new String[] {L.t("Licht verhoogd"), L.t("Verhoogde waterstand"), L.t("Hoogwater"), L.t("Extreem hoogwater")};
    }
    static final int[] CLASS_COLORS = {0xFFF6C04F, 0xFFFF9F43, 0xFFFF7A6B, 0xFFFF5A5A};

    /** Verlaagde waterstand (onder de ondergrens). */
    static final int LOW = 0xFFC084FC;

    /** Hoe een lijn getekend wordt: elke reeks heeft naast een kleur ook een eigen dikte of patroon. */
    static final int VOL = 0, DUN = 1, STIPPELS = 2;

    /** Rand om de gekozen knop van een rij: niet alleen een andere vulkleur. */
    static void rand(android.graphics.drawable.GradientDrawable d, boolean gekozen, float dp) {
        if (gekozen) d.setStroke(Math.round(2 * dp), MEAS);
    }

    /** Kop voor TalkBack, zodat je van kop naar kop kunt springen (vanaf Android 9). */
    static void kop(android.view.View v) {
        if (android.os.Build.VERSION.SDK_INT >= 28) v.setAccessibilityHeading(true);
    }

    /** Verkleint de tekst als het langste woord niet op een regel past (smal scherm, grote letters), zodat geen woord breekt. */
    static void heleWoorden(final android.widget.TextView t) {
        t.addOnLayoutChangeListener(new android.view.View.OnLayoutChangeListener() {
            @Override
            public void onLayoutChange(android.view.View v, int l, int o, int r, int b, int ol, int ot, int or, int ob) {
                if (r - l == or - ol) return;
                float ruimte = r - l - t.getPaddingLeft() - t.getPaddingRight() - 1, woord = 0;
                for (String w : t.getText().toString().split(" ")) woord = Math.max(woord, t.getPaint().measureText(w));
                if (ruimte <= 0 || woord <= ruimte) return;
                final float maat = t.getTextSize() * ruimte / woord;
                t.post(new Runnable() {
                    @Override
                    public void run() {
                        t.setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, maat);
                    }
                });
            }
        });
    }

    /** Heeft de gebruiker animaties uitgezet (Animaties verwijderen in de instellingen van Android)? */
    static boolean minderBeweging() {
        return !android.animation.ValueAnimator.areAnimatorsEnabled();
    }

    private Theme() {}
}
