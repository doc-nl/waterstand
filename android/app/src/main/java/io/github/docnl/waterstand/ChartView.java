package io.github.docnl.waterstand;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.view.View;

import java.util.Calendar;
import java.util.TimeZone;

/**
 * Grafiek met meting (blauw, dik, vervaagd vlak eronder), verwachting (koraalrood) en
 * astronomisch getij (grijs, gestippeld). Opmaak zoals op het ronde scherm van de firmware.
 */
public class ChartView extends View {
    private WaterData data;
    private int hoursBack = 6, hoursAhead = 6;
    private int warnLevel = 0;  // 0 = geen lijn
    private int warnColor = Theme.ERR;

    private final float dp;
    private final Paint grid = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path path = new Path();

    public ChartView(Context ctx) {
        super(ctx);
        dp = ctx.getResources().getDisplayMetrics().density;
        grid.setStrokeWidth(Math.max(1, dp * 0.75f));
        label.setColor(Theme.DIM);
        label.setTextSize(12 * ctx.getResources().getDisplayMetrics().scaledDensity);
        label.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        line.setStyle(Paint.Style.STROKE);
        line.setStrokeCap(Paint.Cap.ROUND);
        line.setStrokeJoin(Paint.Join.ROUND);
        setContentDescription("Grafiek van de waterstand");
    }

    public void setData(WaterData d) {
        data = d;
        invalidate();
    }

    public void setWindow(int back, int ahead) {
        hoursBack = back;
        hoursAhead = ahead;
        invalidate();
    }

    public void setWarn(int level, int color) {
        warnLevel = level;
        warnColor = color;
        invalidate();
    }

    @Override
    protected void onDraw(Canvas canvas) {
        final int first = WaterData.NOW_SLOT - hoursBack * WaterData.SLOTS_PER_HOUR;
        final int count = (hoursBack + hoursAhead) * WaterData.SLOTS_PER_HOUR + 1;
        final int nowIndex = hoursBack * WaterData.SLOTS_PER_HOUR;
        final boolean valid = data != null && data.valid;

        // Bereik van de y-as: stappen van 50 cm (100 bij een groot bereik)
        int lo = Integer.MAX_VALUE, hi = Integer.MIN_VALUE;
        if (valid) {
            for (int s = 0; s < WaterData.SERIES_COUNT; ++s)
                for (int i = 0; i < count; ++i) {
                    int v = data.values[s][first + i];
                    if (v == WaterData.NO_VALUE) continue;
                    lo = Math.min(lo, v);
                    hi = Math.max(hi, v);
                }
        }
        if (lo > hi) {
            lo = -100;
            hi = 100;
        }
        if (warnLevel != 0 && warnLevel > hi) hi = warnLevel;
        int step = (hi - lo) > 250 ? 100 : 50;
        final int rangeLo = (int) Math.floor((lo - 10) / (double) step) * step;
        final int rangeHi = (int) Math.ceil((hi + 10) / (double) step) * step;

        // Ruimte voor de aslabels
        float labelW = label.measureText("−000") + 8 * dp;
        final float left = labelW, right = getWidth() - 8 * dp;
        final float top = 8 * dp, bottom = getHeight() - label.getTextSize() - 14 * dp;
        final float w = right - left, h = bottom - top;

        // Rasterlijnen en labels links
        label.setTextAlign(Paint.Align.RIGHT);
        Paint.FontMetrics fm = label.getFontMetrics();
        for (int v = rangeLo; v <= rangeHi; v += step) {
            float y = yFor(v, rangeLo, rangeHi, top, h);
            grid.setColor(v == 0 ? Theme.ZERO : Theme.GRID);
            canvas.drawLine(left, y, right, y, grid);
            canvas.drawText(Format.signed(v), left - 8 * dp, y - (fm.ascent + fm.descent) / 2, label);
        }

        // Toekomst iets lichter
        float nowX = left + (float) nowIndex * w / (count - 1);
        fill.setShader(null);
        fill.setColor(0x0AFFFFFF);
        canvas.drawRect(nowX, top, right, bottom, fill);

        if (valid) {
            // Grenslijn
            if (warnLevel != 0) {
                float y = yFor(warnLevel, rangeLo, rangeHi, top, h);
                line.setColor(warnColor);
                line.setStrokeWidth(2 * dp);
                line.setStrokeCap(Paint.Cap.BUTT);
                line.setPathEffect(new DashPathEffect(new float[] {6 * dp, 4 * dp}, 0));
                canvas.drawLine(left, y, right, y, line);
            }

            // Astronomisch: gestippeld
            line.setPathEffect(new DashPathEffect(new float[] {5 * dp, 5 * dp}, 0));
            line.setStrokeCap(Paint.Cap.BUTT);
            line.setStrokeWidth(2 * dp);
            line.setColor(Theme.ASTRO);
            drawSeries(canvas, WaterData.ASTRONOMISCH, first, 0, count - 1, count, rangeLo, rangeHi, left, top, w, h);
            line.setPathEffect(null);
            line.setStrokeCap(Paint.Cap.ROUND);

            // Verwachting: verleden dunner en doorschijnend, toekomst vol
            line.setColor((Theme.FCST & 0x00FFFFFF) | 0x5A000000);
            line.setStrokeWidth(2 * dp);
            drawSeries(canvas, WaterData.VERWACHTING, first, 0, nowIndex, count, rangeLo, rangeHi, left, top, w, h);
            line.setColor(Theme.FCST);
            line.setStrokeWidth(3 * dp);
            drawSeries(canvas, WaterData.VERWACHTING, first, nowIndex, count - 1, count, rangeLo, rangeHi, left, top, w, h);

            // Meting met vervaagd vlak
            fill.setShader(new LinearGradient(0, top, 0, bottom, (Theme.MEAS & 0x00FFFFFF) | 0x5A000000,
                    Theme.MEAS & 0x00FFFFFF, Shader.TileMode.CLAMP));
            drawArea(canvas, first, count, rangeLo, rangeHi, left, top, w, h, bottom);
            fill.setShader(null);
            line.setColor(Theme.MEAS);
            line.setStrokeWidth(4 * dp);
            drawSeries(canvas, WaterData.METING, first, 0, count - 1, count, rangeLo, rangeHi, left, top, w, h);

            // Stukken boven de grens in de kleur van de grens
            if (warnLevel != 0) {
                canvas.save();
                canvas.clipRect(left, top - 4 * dp, right, yFor(warnLevel, rangeLo, rangeHi, top, h));
                line.setColor(warnColor);
                line.setStrokeWidth(3 * dp);
                drawSeries(canvas, WaterData.VERWACHTING, first, nowIndex, count - 1, count, rangeLo, rangeHi, left, top, w, h);
                line.setStrokeWidth(4 * dp);
                drawSeries(canvas, WaterData.METING, first, 0, count - 1, count, rangeLo, rangeHi, left, top, w, h);
                canvas.restore();
            }
        }

        // Stippellijn op "nu"
        line.setColor(0x80EAF2F6);
        line.setStrokeWidth(Math.max(1, dp));
        line.setStrokeCap(Paint.Cap.BUTT);
        line.setPathEffect(new DashPathEffect(new float[] {2 * dp, 3 * dp}, 0));
        canvas.drawLine(nowX, top - 4 * dp, nowX, bottom, line);
        line.setPathEffect(null);

        // Punt op de laatste meting
        if (valid) {
            int last = data.lastSlot();
            if (last >= first && last < first + count) {
                float x = left + (float) (last - first) * w / (count - 1);
                float y = yFor(data.lastMeasurement, rangeLo, rangeHi, top, h);
                dot.setColor((Theme.MEAS & 0x00FFFFFF) | 0x40000000);
                canvas.drawCircle(x, y, 9 * dp, dot);
                dot.setColor(Theme.TEXT);
                canvas.drawCircle(x, y, 5 * dp, dot);
            }
        }

        // Uurlabels onder de grafiek
        if (valid) {
            // Kleinste stap (in uren) waarbij de labels elkaar niet raken
            float perHour = w / (hoursBack + hoursAhead);
            float need = label.measureText("00:00") * 1.6f;
            int hourStep = 12;
            for (int st : new int[] {1, 2, 3, 4, 6, 8, 12}) {
                if (st * perHour >= need) {
                    hourStep = st;
                    break;
                }
            }
            long start = data.timeOf(first), end = start + (long) (count - 1) * WaterData.SLOT_SECONDS;
            Calendar cal = Calendar.getInstance(TimeZone.getDefault());
            label.setTextAlign(Paint.Align.CENTER);
            grid.setColor(Theme.ZERO);
            for (long t = (start / 3600 + 1) * 3600; t <= end; t += 3600) {
                cal.setTimeInMillis(t * 1000L);
                int hour = cal.get(Calendar.HOUR_OF_DAY);
                if (hour % hourStep != 0) continue;
                float x = left + (float) (t - start) * w / (end - start);
                if (x < left + 14 * dp || x > right - 14 * dp) continue;
                canvas.drawLine(x, bottom, x, bottom + 5 * dp, grid);
                canvas.drawText(String.format(java.util.Locale.ROOT, "%02d:00", hour), x,
                        bottom + 8 * dp - fm.ascent, label);
            }
        }
    }

    private static float yFor(int value, int lo, int hi, float top, float h) {
        return top + h - (float) (value - lo) * h / (hi - lo);
    }

    private void drawSeries(Canvas canvas, int s, int first, int from, int to, int count, int lo, int hi,
                            float left, float top, float w, float h) {
        path.reset();
        boolean pen = false;
        for (int i = from; i <= to; ++i) {
            int v = data.values[s][first + i];
            if (v == WaterData.NO_VALUE) {
                pen = false;
                continue;
            }
            float x = left + (float) i * w / (count - 1), y = yFor(v, lo, hi, top, h);
            if (pen) path.lineTo(x, y);
            else path.moveTo(x, y);
            pen = true;
        }
        canvas.drawPath(path, line);
    }

    private void drawArea(Canvas canvas, int first, int count, int lo, int hi, float left, float top, float w,
                          float h, float bottom) {
        path.reset();
        float startX = 0, lastX = 0;
        boolean open = false;
        for (int i = 0; i < count; ++i) {
            int v = data.values[WaterData.METING][first + i];
            float x = left + (float) i * w / (count - 1);
            if (v == WaterData.NO_VALUE) {
                if (open) {
                    path.lineTo(lastX, bottom);
                    path.lineTo(startX, bottom);
                    path.close();
                    open = false;
                }
                continue;
            }
            float y = yFor(v, lo, hi, top, h);
            if (!open) {
                path.moveTo(x, y);
                startX = x;
                open = true;
            } else {
                path.lineTo(x, y);
            }
            lastX = x;
        }
        if (open) {
            path.lineTo(lastX, bottom);
            path.lineTo(startX, bottom);
            path.close();
        }
        canvas.drawPath(path, fill);
    }
}
