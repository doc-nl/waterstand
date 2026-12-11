package io.github.docnl.waterstand;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.InsetDrawable;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * Het ene sluitkruisje van de app: rond grijs vlakje met een wit kruis, rechtsboven op elk scherm
 * en elke dialoog (instellingen, informatie, temperatuur, meetpunt kiezen, kaart, maan, planner).
 * Overal hetzelfde symbool, dezelfde grootte (48 dp tikvlak, 36 dp rondje) en het label "Sluiten".
 */
final class Sluitknop {
    /** Maat van het tikvlak in dp. */
    static final int MAAT = 48;

    private Sluitknop() {}

    static ImageButton knop(Context c, View.OnClickListener l) {
        float dp = c.getResources().getDisplayMetrics().density;
        ImageButton close = new ImageButton(c);
        close.setImageResource(R.drawable.ic_close);
        close.setColorFilter(Theme.TEXT);
        close.setContentDescription(L.t("Sluiten"));
        GradientDrawable circle = new GradientDrawable();
        circle.setShape(GradientDrawable.OVAL);
        circle.setColor(0x26FFFFFF);
        close.setBackground(new InsetDrawable(circle, Math.round(6 * dp)));
        int pad = Math.round(13 * dp);
        close.setPadding(pad, pad, pad, pad);
        close.setScaleType(ImageView.ScaleType.FIT_CENTER);
        close.setOnClickListener(l);
        return close;
    }

    /**
     * Zet een titel met het kruisje rechts boven in een dialoog (in plaats van een knop Klaar of
     * Sluiten onderaan). Na het sluiten draait {@code daarna}, als die er is.
     */
    static AlertDialog dialoog(AlertDialog.Builder b, Context c, String title, final Runnable daarna) {
        float dp = c.getResources().getDisplayMetrics().density;
        final AlertDialog[] d = new AlertDialog[1];
        LinearLayout bar = new LinearLayout(c);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(Math.round(24 * dp), Math.round(10 * dp), Math.round(10 * dp), 0);
        TextView t = new TextView(c);
        t.setText(title);
        t.setTextColor(Theme.TEXT);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, 20);
        t.setTypeface(Typeface.DEFAULT_BOLD);
        bar.addView(t, new LinearLayout.LayoutParams(0, -2, 1f));
        int m = Math.round(MAAT * dp);
        bar.addView(knop(c, new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                d[0].dismiss();
                if (daarna != null) daarna.run();
            }
        }), new LinearLayout.LayoutParams(m, m));
        b.setCustomTitle(bar);
        d[0] = b.create();
        return d[0];
    }

    static AlertDialog dialoog(AlertDialog.Builder b, Context c, String title) {
        return dialoog(b, c, title, null);
    }
}
