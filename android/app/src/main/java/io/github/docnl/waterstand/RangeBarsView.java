package io.github.docnl.waterstand;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.Paint;

import java.util.Calendar;

/** Getijverschil per dag, de komende vier weken, als staafjes met een stippellijn op het gemiddelde. */
final class RangeBarsView extends android.view.View {
    private final GetijMaand.Info info;
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final float dp;

    RangeBarsView(Context c, GetijMaand.Info info) {
        super(c);
        this.info = info;
        dp = c.getResources().getDisplayMetrics().density;
        line.setStyle(Paint.Style.STROKE);
        line.setStrokeWidth(Math.max(1, dp));
        line.setColor((Theme.LEG & 0x00FFFFFF) | 0xB3000000);
        line.setPathEffect(new DashPathEffect(new float[] {4 * dp, 4 * dp}, 0));
        label.setColor(Theme.DIM);
        label.setTextSize(11 * c.getResources().getDisplayMetrics().scaledDensity);
        label.setTextAlign(Paint.Align.CENTER);
        setContentDescription(L.t("Getijverschil per dag, de komende vier weken"));
    }

    @Override
    protected void onDraw(Canvas c) {
        int first = info.today, last = Math.min(info.ranges.length - 1, info.today + 27);
        if (last <= first) return;
        int hi = info.mean, lo = info.mean;
        for (int i = first; i <= last; ++i) {
            int r = info.ranges[i];
            if (r == GetijMaand.NONE) continue;
            hi = Math.max(hi, r);
            lo = Math.min(lo, r);
        }
        // Onderkant net onder het kleinste verschil, zodat het verloop goed te zien is
        double base = Math.max(0, lo - (hi - lo) * 0.6 - 1);
        int n = last - first + 1;
        float w = (float) getWidth() / n;
        float labelH = 16 * dp;
        float h = getHeight() - labelH;
        for (int k = 0; k < n; ++k) {
            int i = first + k, r = info.ranges[i];
            if (r == GetijMaand.NONE) continue;
            fill.setColor(i == info.today ? Theme.TEXT : i == info.spring ? Theme.MEAS : i == info.neap ? Theme.ASTRO : Theme.ZERO);
            c.drawRect(k * w + w * 0.15f, y(r, base, hi, h), k * w + w * 0.85f, h, fill);
        }
        float my = y(info.mean, base, hi, h);
        c.drawLine(0, my, getWidth(), my, line);
        // Onder elke maandag (en vandaag) de datum
        Calendar cal = Calendar.getInstance();
        Paint.FontMetrics fm = label.getFontMetrics();
        for (int k = 0; k < n; ++k) {
            cal.setTimeInMillis((info.dayStarts[first + k] + 12 * 3600) * 1000L);
            if (k != 0 && cal.get(Calendar.DAY_OF_WEEK) != Calendar.MONDAY) continue;
            if (k > 0 && k < 3) continue;  // niet over "nu" heen
            String s = k == 0 ? L.t("nu") : String.valueOf(cal.get(Calendar.DAY_OF_MONTH));
            // "nu" begint bij het eerste staafje (gecentreerd valt het links van het scherm af)
            label.setTextAlign(k == 0 ? Paint.Align.LEFT : Paint.Align.CENTER);
            c.drawText(s, k == 0 ? w * 0.15f : k * w + w / 2, h + labelH / 2 - (fm.ascent + fm.descent) / 2, label);
        }
    }

    private static float y(double v, double base, double hi, float h) {
        return (float) (h - (v - base) / Math.max(1, hi - base) * (h - 4));
    }
}
