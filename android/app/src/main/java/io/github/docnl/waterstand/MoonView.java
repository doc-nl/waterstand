package io.github.docnl.waterstand;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.view.View;

/** Maan met het verlichte deel (noordelijk halfrond: wassend rechts verlicht). */
public class MoonView extends View {
    private double phase;
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path path = new Path();
    private final RectF oval = new RectF();

    public MoonView(Context ctx) {
        super(ctx);
    }

    public void setPhase(double p) {
        phase = p;
        setContentDescription(Astro.phaseName(p));
        invalidate();
    }

    @Override
    protected void onDraw(Canvas canvas) {
        float r = Math.min(getWidth(), getHeight()) / 2f;
        draw(canvas, getWidth() / 2f, getHeight() / 2f, r, phase, paint, path, oval);
    }

    /** Tekent de maan met middelpunt (cx, cy) en straal r; ook gebruikt in de getijkalender. */
    static void draw(Canvas canvas, float cx, float cy, float r, double phase, Paint paint, Path path, RectF oval) {
        paint.setStyle(Paint.Style.FILL);
        paint.setColor(Theme.MOON_DARK);
        canvas.drawCircle(cx, cy, r, paint);

        // Verlicht deel: halve schijf aan de verlichte kant plus (of min) een halve ellips
        // met breedte r*|cos(2*pi*fase)| voor de terminator.
        double k = Math.cos(2 * Math.PI * phase);
        boolean waxing = phase < 0.5;
        float ex = (float) (r * Math.abs(k));
        path.reset();
        oval.set(cx - r, cy - r, cx + r, cy + r);
        // Halve schijf: rechts (wassend) of links (afnemend), van boven naar beneden
        path.arcTo(oval, -90, waxing ? 180 : -180, true);
        oval.set(cx - ex, cy - r, cx + ex, cy + r);
        // Terug naar boven langs de terminator. Sikkel (k > 0): ellips aan de verlichte kant;
        // bolle maan (k < 0): ellips aan de donkere kant.
        boolean terminatorOnLitSide = k > 0;
        float sweep = (waxing == terminatorOnLitSide) ? -180 : 180;
        path.arcTo(oval, 90, sweep, false);
        path.close();
        paint.setColor(Theme.MOON_LIT);
        canvas.drawPath(path, paint);

        // Lichte rand, zodat ook een (bijna) nieuwe maan als maan herkenbaar is
        float lw = Math.max(1f, r * 0.07f);
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(lw);
        paint.setColor((Theme.MOON_LIT & 0x00FFFFFF) | 0x73000000);
        canvas.drawCircle(cx, cy, r - lw / 2f, paint);
        paint.setStyle(Paint.Style.FILL);
    }
}
