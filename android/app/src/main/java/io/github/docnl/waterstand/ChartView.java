package io.github.docnl.waterstand;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Shader;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.view.GestureDetector;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import android.view.View;

import java.util.Calendar;
import java.util.TimeZone;

/**
 * Grafiek met meting (blauw, dik, vervaagd vlak eronder), verwachting (koraalrood) en
 * astronomisch getij (grijs, gestippeld). Opmaak zoals op het ronde scherm van de firmware.
 *
 * Bediening: knijpen = traploos zoomen (1 tot 48 uur), slepen = terug of vooruit in de tijd,
 * dubbeltik of de knop "nu" = terug naar het standaardvenster rond nu, tik = volgende
 * vaste zoomstand, lang drukken = instellingen (die twee via {@link Listener}).
 */
public class ChartView extends View {
    /** Tik en lang drukken gaan naar de activity. */
    public interface Listener {
        void onTap();

        void onLongPress();

        /** Venster verschoven of gezoomd (of teruggezet): de cursor is veranderd. */
        void onViewChanged();
    }

    public static final float MIN_SPAN_H = 1f, MAX_SPAN_H = 48f;

    private WaterData data;
    private int hoursBack = 6, hoursAhead = 6;
    /** Zichtbaar venster in uren t.o.v. nu (negatief = verleden). */
    private float viewFrom = -6, viewTo = 6;
    private Listener listener;
    private final GestureDetector gestures;
    private final ScaleGestureDetector scaler;
    private final RectF nowButton = new RectF();
    private float plotLeft, plotW;
    private float curLo = Float.NaN, curHi = Float.NaN;
    private boolean touching;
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

        gestures = new GestureDetector(ctx, new GestureDetector.SimpleOnGestureListener() {
            @Override
            public boolean onDown(MotionEvent e) {
                return true;
            }

            @Override
            public boolean onSingleTapConfirmed(MotionEvent e) {
                if (isMoved() && nowButton.contains(e.getX(), e.getY())) {
                    resetView();
                } else if (listener != null) {
                    listener.onTap();
                }
                return true;
            }

            @Override
            public boolean onDoubleTap(MotionEvent e) {
                resetView();
                return true;
            }

            @Override
            public void onLongPress(MotionEvent e) {
                if (!scaler.isInProgress() && listener != null) listener.onLongPress();
            }

            @Override
            public boolean onScroll(MotionEvent e1, MotionEvent e2, float dx, float dy) {
                if (scaler.isInProgress() || plotW <= 0) return false;
                panBy(dx * (viewTo - viewFrom) / plotW);
                return true;
            }
        });
        scaler = new ScaleGestureDetector(ctx, new ScaleGestureDetector.SimpleOnScaleGestureListener() {
            @Override
            public boolean onScale(ScaleGestureDetector d) {
                if (plotW <= 0) return false;
                float focus = viewFrom + (d.getFocusX() - plotLeft) / plotW * (viewTo - viewFrom);
                zoomBy(d.getScaleFactor(), focus);
                return true;
            }
        });
    }

    public void setListener(Listener l) {
        listener = l;
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        if (e.getActionMasked() == MotionEvent.ACTION_DOWN && getParent() != null)
            getParent().requestDisallowInterceptTouchEvent(true);
        int act = e.getActionMasked();
        if (act == MotionEvent.ACTION_DOWN) touching = true;
        scaler.onTouchEvent(e);
        gestures.onTouchEvent(e);
        if (act == MotionEvent.ACTION_UP || act == MotionEvent.ACTION_CANCEL) {
            touching = false;
            invalidate();  // bereik vloeiend naar het nieuwe venster
        }
        return true;
    }

    /** Hoeveel uur terug en vooruit er gegevens zijn. */
    private static float dataBackH() {
        return WaterData.NOW_SLOT / (float) WaterData.SLOTS_PER_HOUR;
    }

    private static float dataAheadH() {
        return (WaterData.GRID_SLOTS - 1 - WaterData.NOW_SLOT) / (float) WaterData.SLOTS_PER_HOUR;
    }

    /** Zoomt met factor `scale` (groter = inzoomen) rond het tijdstip `focus` (uren t.o.v. nu). */
    public void zoomBy(float scale, float focus) {
        if (scale <= 0) return;
        float span = viewTo - viewFrom;
        float newSpan = Math.max(MIN_SPAN_H, Math.min(MAX_SPAN_H, span / scale));
        float k = newSpan / span;
        setView(focus - (focus - viewFrom) * k, focus + (viewTo - focus) * k);
    }

    /** Schuift het venster `hours` uur op (positief = later). */
    public void panBy(float hours) {
        setView(viewFrom + hours, viewTo + hours);
    }

    private void setView(float from, float to) {
        float span = to - from;
        if (from < -dataBackH()) {
            from = -dataBackH();
            to = from + span;
        }
        if (to > dataAheadH()) {
            to = dataAheadH();
            from = Math.max(-dataBackH(), to - span);
        }
        viewFrom = from;
        viewTo = to;
        invalidate();
        if (listener != null) listener.onViewChanged();
    }

    /** Terug naar het standaardvenster uit de instellingen. */
    public void resetView() {
        viewFrom = -hoursBack;
        viewTo = hoursAhead;
        invalidate();
        if (listener != null) listener.onViewChanged();
    }

    /**
     * Slot onder de cursor: vaste plek in het venster, waar "nu" in het standaardvenster
     * staat (zoals op het 4.3B-scherm). -1 als het venster niet verschoven is (dan geldt nu).
     */
    public int cursorSlot() {
        if (!isMoved()) return -1;
        float frac = hoursBack / (float) (hoursBack + hoursAhead);
        float h = viewFrom + frac * (viewTo - viewFrom);
        int slot = Math.round(WaterData.NOW_SLOT + h * WaterData.SLOTS_PER_HOUR);
        return Math.max(0, Math.min(WaterData.GRID_SLOTS - 1, slot));
    }

    /** Wijkt het venster af van de standaard (geschoven of gezoomd)? */
    public boolean isMoved() {
        return Math.abs(viewFrom + hoursBack) > 0.05f || Math.abs(viewTo - hoursAhead) > 0.05f;
    }

    public float viewFrom() {
        return viewFrom;
    }

    public float viewTo() {
        return viewTo;
    }

    public void setData(WaterData d) {
        data = d;
        invalidate();
    }

    /** Standaardvenster; zet het zichtbare venster alleen terug als de standaard verandert. */
    public void setWindow(int back, int ahead) {
        if (back == hoursBack && ahead == hoursAhead) return;
        hoursBack = back;
        hoursAhead = ahead;
        resetView();
    }

    public void setWarn(int level, int color) {
        warnLevel = level;
        warnColor = color;
        invalidate();
    }

    @Override
    protected void onDraw(Canvas canvas) {
        // Zichtbare slots: één extra aan beide kanten, zodat de lijn tot de rand doorloopt
        final int sph = WaterData.SLOTS_PER_HOUR;
        final int first = Math.max(0, (int) Math.floor(WaterData.NOW_SLOT + viewFrom * sph));
        final int lastSlot = Math.min(WaterData.GRID_SLOTS - 1, (int) Math.ceil(WaterData.NOW_SLOT + viewTo * sph));
        final int count = lastSlot - first + 1;
        final int nowIndex = WaterData.NOW_SLOT - first;
        final boolean valid = data != null && data.valid;

        // Bereik van de y-as uit de zichtbare waarden. Het bereik loopt vloeiend mee (geen
        // sprongen van 50 cm tijdens het slepen) en wordt tijdens het slepen alleen ruimer.
        int lo = Integer.MAX_VALUE, hi = Integer.MIN_VALUE;
        if (valid) {
            int a = Math.max(0, (int) Math.floor(WaterData.NOW_SLOT + viewFrom * sph));
            int b = Math.min(WaterData.GRID_SLOTS - 1, (int) Math.ceil(WaterData.NOW_SLOT + viewTo * sph));
            for (int s = 0; s < WaterData.SERIES_COUNT; ++s)
                for (int i = a; i <= b; ++i) {
                    int v = data.values[s][i];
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
        float tLo = lo - 15, tHi = hi + 15;
        if (tHi - tLo < 60) {
            float mid = (tLo + tHi) / 2;
            tLo = mid - 30;
            tHi = mid + 30;
        }
        if (Float.isNaN(curLo)) {
            curLo = tLo;
            curHi = tHi;
        } else if (touching) {
            curLo = Math.min(curLo, tLo);
            curHi = Math.max(curHi, tHi);
        } else {
            curLo += (tLo - curLo) * 0.25f;
            curHi += (tHi - curHi) * 0.25f;
            if (Math.abs(tLo - curLo) < 0.5f && Math.abs(tHi - curHi) < 0.5f) {
                curLo = tLo;
                curHi = tHi;
            } else {
                postInvalidateOnAnimation();
            }
        }
        final float rangeLo = curLo, rangeHi = curHi;
        final int step = rangeHi - rangeLo > 400 ? 100 : rangeHi - rangeLo > 160 ? 50 : 25;

        // Ruimte voor de aslabels
        float labelW = label.measureText("−000") + 8 * dp;
        final float left = labelW, right = getWidth() - 8 * dp;
        final float top = 8 * dp, bottom = getHeight() - label.getTextSize() - 14 * dp;
        final float w = right - left, h = bottom - top;
        plotLeft = left;
        plotW = w;
        // x van slot-index i (t.o.v. first)
        final float x0 = left + ((first - WaterData.NOW_SLOT) / (float) sph - viewFrom) * w / (viewTo - viewFrom);
        final float dx = w / ((viewTo - viewFrom) * sph);
        xStart = x0;
        xStep = dx;

        // Rasterlijnen en labels links
        label.setTextAlign(Paint.Align.RIGHT);
        Paint.FontMetrics fm = label.getFontMetrics();
        for (int v = (int) Math.ceil(rangeLo / step) * step; v <= rangeHi; v += step) {
            float y = yFor(v, rangeLo, rangeHi, top, h);
            grid.setColor(v == 0 ? Theme.ZERO : Theme.GRID);
            canvas.drawLine(left, y, right, y, grid);
            canvas.drawText(Format.signed(v), left - 8 * dp, y - (fm.ascent + fm.descent) / 2, label);
        }

        // Toekomst iets lichter
        float nowX = x0 + nowIndex * dx;
        fill.setShader(null);
        fill.setColor(0x0AFFFFFF);
        if (nowX < right) canvas.drawRect(Math.max(left, nowX), top, right, bottom, fill);
        canvas.save();
        canvas.clipRect(left, top - 10 * dp, right, bottom);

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
            final int nowI = Math.max(0, Math.min(count - 1, nowIndex));
            if (nowIndex > 0)
                drawSeries(canvas, WaterData.VERWACHTING, first, 0, nowI, count, rangeLo, rangeHi, left, top, w, h);
            line.setColor(Theme.FCST);
            line.setStrokeWidth(3 * dp);
            if (nowIndex < count - 1)
                drawSeries(canvas, WaterData.VERWACHTING, first, nowI, count - 1, count, rangeLo, rangeHi, left, top, w, h);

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
                if (nowIndex < count - 1)
                    drawSeries(canvas, WaterData.VERWACHTING, first, Math.max(0, nowIndex), count - 1, count, rangeLo, rangeHi, left, top, w, h);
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
        if (nowX >= left && nowX <= right) canvas.drawLine(nowX, top - 4 * dp, nowX, bottom, line);
        line.setPathEffect(null);

        // Punt op de laatste meting
        if (valid) {
            int last = data.lastSlot();
            if (last >= first && last < first + count) {
                float x = x0 + (last - first) * dx;
                float y = yFor(data.lastMeasurement, rangeLo, rangeHi, top, h);
                dot.setColor((Theme.MEAS & 0x00FFFFFF) | 0x40000000);
                canvas.drawCircle(x, y, 9 * dp, dot);
                dot.setColor(Theme.TEXT);
                canvas.drawCircle(x, y, 5 * dp, dot);
            }
        }

        // Cursor: lijn met punten op de reeksen; het getal en de legenda horen hierbij
        int cs = cursorSlot();
        if (valid && cs >= 0) {
            float x = xStart + (cs - first) * xStep;
            line.setColor(0xCCEAF2F6);
            line.setStrokeWidth(Math.max(1, 1.5f * dp));
            line.setPathEffect(null);
            canvas.drawLine(x, top - 4 * dp, x, bottom, line);
            int[] cols = {Theme.MEAS, Theme.FCST, Theme.ASTRO};
            for (int s2 = WaterData.SERIES_COUNT - 1; s2 >= 0; --s2) {
                int v = data.valueAt(s2, cs);
                if (v == WaterData.NO_VALUE) continue;
                dot.setColor(cols[s2]);
                canvas.drawCircle(x, yFor(v, rangeLo, rangeHi, top, h), 4.5f * dp, dot);
            }
        }
        canvas.restore();

        // Uurlabels onder de grafiek
        if (valid) {
            // Kleinste stap (in uren) waarbij de labels elkaar niet raken
            float perHour = w / (viewTo - viewFrom);
            float need = label.measureText("00:00") * 1.6f;
            int hourStep = 24;
            for (int st : new int[] {1, 2, 3, 4, 6, 8, 12, 24}) {
                if (st * perHour >= need) {
                    hourStep = st;
                    break;
                }
            }
            long nowT = data.timeOf(WaterData.NOW_SLOT);
            long start = nowT + (long) (viewFrom * 3600), end = nowT + (long) (viewTo * 3600);
            boolean showDay = viewTo - viewFrom > 20 || viewFrom < -12 || viewTo > 12;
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
                String txt = hour == 0 && showDay ? DAYS[cal.get(Calendar.DAY_OF_WEEK) - 1] + " "
                        + cal.get(Calendar.DAY_OF_MONTH) : String.format(java.util.Locale.ROOT, "%02d:00", hour);
                canvas.drawText(txt, x, bottom + 8 * dp - fm.ascent, label);
            }
        }

        // Knop "nu" zodra het venster verschoven of gezoomd is
        if (isMoved()) {
            String txt = "\u21BA nu";
            label.setTextAlign(Paint.Align.CENTER);
            float tw = label.measureText(txt);
            float bh = label.getTextSize() + 14 * dp, bw = tw + 24 * dp;
            nowButton.set(right - bw - 4 * dp, top + 4 * dp, right - 4 * dp, top + 4 * dp + bh);
            fill.setShader(null);
            fill.setColor(0xE0142838);
            canvas.drawRoundRect(nowButton, bh / 2, bh / 2, fill);
            label.setColor(Theme.MEAS);
            canvas.drawText(txt, nowButton.centerX(), nowButton.centerY() - (fm.ascent + fm.descent) / 2, label);
            label.setColor(Theme.DIM);
        } else {
            nowButton.setEmpty();
        }
    }

    private static final String[] DAYS = {"zo", "ma", "di", "wo", "do", "vr", "za"};
    private float xStart, xStep;

    private static float yFor(int value, float lo, float hi, float top, float h) {
        return top + h - (value - lo) * h / (hi - lo);
    }

    private void drawSeries(Canvas canvas, int s, int first, int from, int to, int count, float lo, float hi,
                            float left, float top, float w, float h) {
        path.reset();
        boolean pen = false;
        for (int i = from; i <= to; ++i) {
            int v = data.values[s][first + i];
            if (v == WaterData.NO_VALUE) {
                pen = false;
                continue;
            }
            float x = xStart + i * xStep, y = yFor(v, lo, hi, top, h);
            if (pen) path.lineTo(x, y);
            else path.moveTo(x, y);
            pen = true;
        }
        canvas.drawPath(path, line);
    }

    private void drawArea(Canvas canvas, int first, int count, float lo, float hi, float left, float top, float w,
                          float h, float bottom) {
        path.reset();
        float startX = 0, lastX = 0;
        boolean open = false;
        for (int i = 0; i < count; ++i) {
            int v = data.values[WaterData.METING][first + i];
            float x = xStart + i * xStep;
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
