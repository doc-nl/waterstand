package io.github.docnl.waterstand;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.View;

/**
 * Getijklok: wijzer op de maanfase, nieuwe maan boven en volle maan onder. Blauw is springtij
 * (1 tot 4 dagen na nieuwe en volle maan), grijs gestreept doodtij (1 tot 4 dagen na een kwartier).
 */
public class TideClockView extends View {
    private double phase;
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF oval = new RectF();
    private final float dp;

    public TideClockView(Context ctx) {
        super(ctx);
        dp = ctx.getResources().getDisplayMetrics().density;
    }

    public void setPhase(double p) {
        phase = p;
        invalidate();
    }

    @Override
    protected void onDraw(Canvas canvas) {
        float r = Math.min(getWidth(), getHeight()) / 2f - 4 * dp;
        float cx = getWidth() / 2f, cy = getHeight() / 2f;
        final double perDay = 360.0 / WaterData.SYNODIC;

        // Streepjes per dag
        paint.setColor(Theme.ZERO);
        paint.setStrokeWidth(2 * dp);
        for (int d = 0; d < 30; ++d) {
            double a = Math.toRadians(d * perDay - 90);
            canvas.drawLine(cx + (float) Math.cos(a) * (r - 6 * dp), cy + (float) Math.sin(a) * (r - 6 * dp),
                    cx + (float) Math.cos(a) * r, cy + (float) Math.sin(a) * r, paint);
        }
        // Gekleurde bogen
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(6 * dp);
        float ar = r - 14 * dp;
        oval.set(cx - ar, cy - ar, cx + ar, cy + ar);
        for (int k = 0; k < 4; ++k) {
            paint.setColor(k % 2 == 0 ? Theme.MEAS : Theme.ASTRO);
            paint.setPathEffect(k % 2 == 0 ? null : new android.graphics.DashPathEffect(new float[] {4 * dp, 3 * dp}, 0));
            canvas.drawArc(oval, (float) (k * 90 + perDay - 90), (float) (3 * perDay), false, paint);
        }
        paint.setPathEffect(null);
        paint.setStyle(Paint.Style.FILL);
        // Wijzer
        double a = Math.toRadians(phase * 360 - 90);
        paint.setColor(Theme.TEXT);
        paint.setStrokeWidth(3 * dp);
        paint.setStrokeCap(Paint.Cap.ROUND);
        canvas.drawLine(cx, cy, cx + (float) Math.cos(a) * (r - 20 * dp), cy + (float) Math.sin(a) * (r - 20 * dp), paint);
        canvas.drawCircle(cx, cy, 5 * dp, paint);
    }
}
