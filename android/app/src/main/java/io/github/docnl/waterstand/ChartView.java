package io.github.docnl.waterstand;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.MotionEvent;
import android.view.View;
import android.view.accessibility.AccessibilityNodeInfo;

import java.util.ArrayList;
import java.util.Calendar;
import java.util.List;
import java.util.Locale;
import java.util.TimeZone;

/**
 * Grafiek met meting (blauw, dik, vervaagd vlak eronder), verwachting (koraalrood, dun)
 * en astronomisch getij (grijs, gestippeld). Opmaak zoals op het ronde scherm van de firmware.
 *
 * Bediening (zoals de 4.3B en iOS): één vinger = de cursorlijn verslepen (tot aan de randen),
 * het grote getal loopt mee; twee vingers = knijpen om te zoomen (1 tot 96 uur) en samen opzij
 * om te schuiven; dubbeltik of de knop "↺ Nu" = terug naar het standaardvenster; lang drukken
 * = instellingen. Een gewone tik doet niets.
 */
public class ChartView extends View {
    /** Lang drukken en veranderingen van venster of cursor gaan naar de activity. */
    public interface Listener {
        void onLongPress();

        /** Venster of cursor veranderd (of teruggezet). */
        void onViewChanged();
    }

    /** Lijn voor een grens: het eigen niveau altijd, grenzen van Rijkswaterstaat alleen binnen bereik. */
    public static final class LevelLine {
        final int value, color;
        final boolean dim, always;
        final String text;

        public LevelLine(int value, int color, boolean dim, String text, boolean always) {
            this.value = value;
            this.color = color;
            this.dim = dim;
            this.text = text;
            this.always = always;
        }
    }

    public static final float MIN_SPAN_H = 1f,
            MAX_SPAN_H = WaterData.MAX_HOURS + WaterData.FETCH_HOURS_AHEAD;  // 96 uur: alles wat is opgehaald

    private WaterData data;
    private int hoursBack = 12, hoursAhead = 12;
    /** Zichtbaar venster in uren t.o.v. nu (negatief = verleden). */
    private float viewFrom = -12, viewTo = 12;
    /** Door de gebruiker geplaatste cursorlijn, in uren t.o.v. nu; NaN = geen. */
    private float cursorT = Float.NaN;
    private Listener listener;
    private final RectF nowButton = new RectF();
    private float plotLeft, plotW;
    private float curLo = Float.NaN, curHi = Float.NaN;

    private List<LevelLine> levelLines = new ArrayList<>();
    private int activeLevel = Integer.MIN_VALUE;  // gehaalde grens, of MIN_VALUE
    private boolean activeLow;
    private int activeColor = Theme.ERR;

    private final float dp;
    private final Paint grid = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint small = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path path = new Path();
    private float xStart, xStep;

    // Aanraken
    private enum Kind { NONE, DRAG, PINCH, PINCH_DONE, LONG_PRESSED }

    private Kind kind = Kind.NONE;
    private boolean touching, moved;
    private float startX, startY, dist0 = 1;
    private float pinchSpan, pinchFocusT;
    private long lastTapEnd;
    private float lastTapX, lastTapY;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable longPress = new Runnable() {
        @Override
        public void run() {
            if (kind == Kind.NONE && !moved && touching) {
                kind = Kind.LONG_PRESSED;
                performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS);
                if (listener != null) listener.onLongPress();
            }
        }
    };

    public ChartView(Context ctx) {
        super(ctx);
        dp = ctx.getResources().getDisplayMetrics().density;
        // Zelfde grens als de rest van het hoofdscherm, anders vallen de getallen langs de as over elkaar
        android.util.DisplayMetrics dm = ctx.getResources().getDisplayMetrics();
        float sp = Math.min(dm.scaledDensity, dm.density * MainActivity.MAX_HOOFD);
        grid.setStrokeWidth(Math.max(1, dp * 0.75f));
        label.setColor(Theme.DIM);
        label.setTextSize(12 * sp);
        label.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        small.setTextSize(11 * sp);
        small.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        line.setStyle(Paint.Style.STROKE);
        line.setStrokeCap(Paint.Cap.ROUND);
        line.setStrokeJoin(Paint.Join.ROUND);
        setContentDescription(L.t("Grafiek van de waterstand"));
        setFocusable(true);
        setAccessibilityDelegate(new A11y());
    }

    // ---- Toegankelijkheid (TalkBack) ------------------------------------------------------

    /** Korte tekst van de cursor ("za 14:20: gemeten +85 cm NAP"), door de activity gezet. */
    private String a11yCursor = "";

    public void setA11yCursorText(String s) {
        a11yCursor = s != null ? s : "";
    }

    /** Uren t.o.v. nu waar de cursorlijn staat, of nu als er geen cursor is. */
    private float cursorHours() {
        int s = cursorLineSlot();
        if (s < 0) return Math.max(viewFrom, Math.min(viewTo, 0));
        return (s - WaterData.NOW_SLOT) / (float) WaterData.SLOTS_PER_HOUR;
    }

    /**
     * Cursor een stap verder (dir = +1) of terug: ongeveer 1/24 van het venster, op hele 10
     * minuten; voorbij de rand schuift het venster mee.
     */
    public void stepCursor(int dir) {
        float sph = WaterData.SLOTS_PER_HOUR;
        float step = Math.max(1 / sph, Math.round((viewTo - viewFrom) / 24 * sph) / sph);
        float t = cursorHours() + dir * step;
        if (t > viewTo) panBy(t - viewTo);
        else if (t < viewFrom) panBy(t - viewFrom);
        setCursor(t);
    }

    /** "Van 12 uur terug tot 12 uur vooruit". */
    public String windowText() {
        return L.t("Van {0} tot {1}", reachPart(viewFrom), reachPart(viewTo));
    }

    private static String reachPart(float h) {
        if (Math.abs(h) < 0.5f) return L.t("nu");
        String r = Format.reach(Math.abs(h)).replace("+", "");
        return h < 0 ? L.t("{0} terug", r) : L.t("{0} vooruit", r);
    }

    /**
     * TalkBack: vegen omhoog/omlaag (scrollen) verschuift de cursor door de tijd; acties voor
     * zoomen, schuiven en terug naar nu, in plaats van knijpen en slepen.
     */
    private final class A11y extends AccessibilityDelegate {
        @Override
        public void onInitializeAccessibilityNodeInfo(View host, AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(host, info);
            info.setScrollable(true);
            info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD);
            info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD);
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(R.id.a11y_zoom_in, L.t("Inzoomen")));
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(R.id.a11y_zoom_out, L.t("Uitzoomen")));
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(R.id.a11y_earlier, L.t("Eerder")));
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(R.id.a11y_later, L.t("Later")));
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(R.id.a11y_now, L.t("Terug naar nu")));
        }

        @Override
        public boolean performAccessibilityAction(View host, int action, android.os.Bundle args) {
            if (action == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD || action == AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD) {
                stepCursor(action == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD ? 1 : -1);
                announceForAccessibility(a11yCursor);
                return true;
            }
            if (action == R.id.a11y_zoom_in || action == R.id.a11y_zoom_out) {
                zoomBy(action == R.id.a11y_zoom_in ? 2 : 0.5f, cursorHours());
                announceForAccessibility(windowText());
                return true;
            }
            if (action == R.id.a11y_earlier || action == R.id.a11y_later) {
                panBy((action == R.id.a11y_later ? 1 : -1) * (viewTo - viewFrom) / 2);
                announceForAccessibility(windowText());
                return true;
            }
            if (action == R.id.a11y_now) {
                resetView();
                announceForAccessibility(a11yCursor);
                return true;
            }
            return super.performAccessibilityAction(host, action, args);
        }
    }

    /** Toetsenbord of schakelaar: pijl links en rechts verzetten de cursor, zoals slepen. */
    @Override
    public boolean onKeyDown(int keyCode, android.view.KeyEvent event) {
        if (keyCode == android.view.KeyEvent.KEYCODE_DPAD_LEFT || keyCode == android.view.KeyEvent.KEYCODE_DPAD_RIGHT) {
            stepCursor(keyCode == android.view.KeyEvent.KEYCODE_DPAD_RIGHT ? 1 : -1);
            return true;
        }
        return super.onKeyDown(keyCode, event);
    }

    public void setListener(Listener l) {
        listener = l;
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

    /** Opgeteld bij de labels van de y-as: NAP boven ALAT als de hoogte t.o.v. ALAT getoond wordt. */
    private int shift;

    public void setShift(int s) {
        if (s == shift) return;
        shift = s;
        invalidate();
    }

    /** Grenslijnen en de gehaalde grens (MIN_VALUE = geen); low = ondergrens (verlaagd). */
    public void setLevels(List<LevelLine> lines, int active, boolean low, int color) {
        levelLines = lines;
        activeLevel = active;
        activeLow = low;
        activeColor = color;
        invalidate();
    }

    // ---- Venster en cursor ---------------------------------------------------------------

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

    /** Venster vanaf `from` met lengte `span` (na zoomen of schuiven met twee vingers). */
    public void setViewWindow(float from, float span) {
        float sp = Math.max(MIN_SPAN_H, Math.min(MAX_SPAN_H, span));
        setView(from, from + sp);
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
        if (!Float.isNaN(cursorT)) cursorT = Math.max(viewFrom, Math.min(viewTo, cursorT));
        changed();
    }

    /** Terug naar het standaardvenster uit de instellingen, cursor weg. */
    public void resetView() {
        viewFrom = -hoursBack;
        viewTo = hoursAhead;
        cursorT = Float.NaN;
        changed();
    }

    /** Cursorlijn op een tijdstip (uren t.o.v. nu), binnen het venster. */
    public void setCursor(float hours) {
        cursorT = Math.max(viewFrom, Math.min(viewTo, hours));
        changed();
    }

    private void changed() {
        invalidate();
        if (listener != null) listener.onViewChanged();
    }

    /** Wijkt het venster af van de standaard (geschoven of gezoomd)? */
    public boolean isMoved() {
        return Math.abs(viewFrom + hoursBack) > 0.05f || Math.abs(viewTo - hoursAhead) > 0.05f;
    }

    /** Knop "Nu" tonen: venster verschoven/gezoomd of cursor geplaatst. */
    public boolean showNow() {
        return isMoved() || !Float.isNaN(cursorT);
    }

    public float viewFrom() {
        return viewFrom;
    }

    public float viewTo() {
        return viewTo;
    }

    /**
     * Slot van de cursorlijn: door de gebruiker geplaatst (binnen het venster), of bij een
     * verschoven venster op de plek waar "nu" in het standaardvenster staat. -1 als er geen
     * cursor is.
     */
    public int cursorLineSlot() {
        if (data == null || !data.valid) return -1;
        float h;
        if (!Float.isNaN(cursorT)) {
            h = Math.max(viewFrom, Math.min(viewTo, cursorT));
        } else if (isMoved()) {
            float frac = hoursBack / (float) (hoursBack + hoursAhead);
            h = viewFrom + frac * (viewTo - viewFrom);
        } else {
            return -1;
        }
        int slot = Math.round(WaterData.NOW_SLOT + h * WaterData.SLOTS_PER_HOUR);
        return Math.max(0, Math.min(WaterData.GRID_SLOTS - 1, slot));
    }

    /** Slot waar het grote getal bij hoort, of -1 voor de actuele meting (ook binnen 10 min van nu). */
    public int cursorSlot() {
        int s = cursorLineSlot();
        if (s < 0 || Math.abs(s - WaterData.NOW_SLOT) <= 1) return -1;
        return s;
    }

    // ---- Aanraken (zelfde afhandeling als iOS en de firmware) -----------------------------

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        int act = e.getActionMasked();
        switch (act) {
            case MotionEvent.ACTION_DOWN:
                if (getParent() != null) getParent().requestDisallowInterceptTouchEvent(true);
                touching = true;
                moved = false;
                kind = Kind.NONE;
                startX = e.getX();
                startY = e.getY();
                handler.removeCallbacks(longPress);
                handler.postDelayed(longPress, 500);
                break;
            case MotionEvent.ACTION_POINTER_DOWN:
                if (e.getPointerCount() >= 2 && kind != Kind.PINCH) {
                    handler.removeCallbacks(longPress);
                    kind = Kind.PINCH;
                    moved = true;
                    dist0 = Math.max(1, dist(e));
                    float mid = (e.getX(0) + e.getX(1)) / 2;
                    pinchSpan = viewTo - viewFrom;
                    pinchFocusT = viewFrom + (mid - plotLeft) / Math.max(1, plotW) * pinchSpan;
                }
                break;
            case MotionEvent.ACTION_MOVE:
                if (kind == Kind.PINCH && e.getPointerCount() >= 2) {
                    if (plotW <= 0) break;
                    float scale = Math.max(1, dist(e)) / dist0;
                    float mid = (e.getX(0) + e.getX(1)) / 2;
                    // Het tijdstip onder het midden van de vingers blijft onder dat midden: zo
                    // zoomt en schuift de grafiek met twee vingers tegelijk.
                    float span = Math.max(MIN_SPAN_H, Math.min(MAX_SPAN_H, pinchSpan / scale));
                    float f = (mid - plotLeft) / plotW;
                    setViewWindow(pinchFocusT - f * span, span);
                } else if (kind == Kind.NONE || kind == Kind.DRAG) {
                    float x = e.getX(), y = e.getY();
                    if (!moved && Math.hypot(x - startX, y - startY) > 8 * dp) {
                        moved = true;
                        handler.removeCallbacks(longPress);
                        kind = Kind.DRAG;
                    }
                    if (kind == Kind.DRAG && plotW > 0) {
                        float f = Math.max(0, Math.min(1, (x - plotLeft) / plotW));
                        setCursor(viewFrom + f * (viewTo - viewFrom));
                    }
                }
                // na knijpen met één vinger los: niet ineens de cursor verplaatsen
                break;
            case MotionEvent.ACTION_POINTER_UP:
                if (kind == Kind.PINCH && e.getPointerCount() - 1 < 2) kind = Kind.PINCH_DONE;
                break;
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL:
                handler.removeCallbacks(longPress);
                if (act == MotionEvent.ACTION_UP && kind == Kind.NONE && !moved) tapped(e.getX(), e.getY());
                kind = Kind.NONE;
                touching = false;
                invalidate();  // bereik vloeiend naar het nieuwe venster
                break;
            default:
                break;
        }
        return true;
    }

    private static float dist(MotionEvent e) {
        return (float) Math.hypot(e.getX(0) - e.getX(1), e.getY(0) - e.getY(1));
    }

    private void tapped(float x, float y) {
        if (showNow() && nowButton.contains(x, y)) {
            lastTapEnd = 0;
            resetView();
            return;
        }
        // Een tweede tik binnen 0,3 s vlak bij de eerste is een dubbeltik (terug naar nu);
        // een gewone tik zet de cursor op die plek, zodat slepen niet nodig is (WCAG 2.5.7)
        long now = SystemClock.uptimeMillis();
        if (now - lastTapEnd < 300 && Math.hypot(x - lastTapX, y - lastTapY) < 40 * dp) {
            lastTapEnd = 0;
            resetView();
        } else {
            lastTapEnd = now;
            lastTapX = x;
            lastTapY = y;
            if (plotW > 0) {
                float f = Math.max(0, Math.min(1, (x - plotLeft) / plotW));
                setCursor(viewFrom + f * (viewTo - viewFrom));
            }
        }
    }

    // ---- Tekenen --------------------------------------------------------------------------

    @Override
    protected void onDraw(Canvas canvas) {
        final int sph = WaterData.SLOTS_PER_HOUR;
        final int first = Math.max(0, (int) Math.floor(WaterData.NOW_SLOT + viewFrom * sph));
        final int lastSlot = Math.min(WaterData.GRID_SLOTS - 1, (int) Math.ceil(WaterData.NOW_SLOT + viewTo * sph));
        final int count = lastSlot - first + 1;
        final int nowIndex = WaterData.NOW_SLOT - first;
        final boolean valid = data != null && data.valid;

        // Bereik van de y-as uit de zichtbare waarden. Loopt vloeiend mee (geen sprongen van
        // 50 cm) en wordt tijdens slepen of knijpen alleen ruimer.
        int lo = Integer.MAX_VALUE, hi = Integer.MIN_VALUE;
        if (valid) {
            for (int s = 0; s < WaterData.SERIES_COUNT; ++s)
                for (int i = first; i <= lastSlot; ++i) {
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
        // Een gehaalde grens en een eigen niveau altijd in beeld
        if (activeLevel != Integer.MIN_VALUE) {
            lo = Math.min(lo, activeLevel);
            hi = Math.max(hi, activeLevel);
        }
        for (LevelLine l : levelLines) {
            if (!l.always) continue;
            lo = Math.min(lo, l.value);
            hi = Math.max(hi, l.value);
        }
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
        } else if (Theme.minderBeweging()) {
            curLo = tLo;
            curHi = tHi;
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
        int step = rangeHi - rangeLo > 400 ? 100 : rangeHi - rangeLo > 160 ? 50 : 25;

        // Ruimte voor de aslabels
        // Breed genoeg voor het langste getal (Epen Geul Cottessen: +11975), minstens drie cijfers
        int digits = Math.max(3, String.valueOf((int) Math.ceil(Math.max(Math.abs(rangeLo + shift), Math.abs(rangeHi + shift)))).length());
        StringBuilder proto = new StringBuilder("−");
        for (int i = 0; i < digits; i++) proto.append('0');
        float labelW = label.measureText(proto.toString()) + 8 * dp;
        final float left = labelW, right = getWidth() - 8 * dp;
        final float top = 8 * dp, bottom = getHeight() - label.getTextSize() - 14 * dp;
        final float w = right - left, h = bottom - top;
        if (w <= 0 || h <= 0 || count < 2) return;
        // Lage grafiek of grote letters: minder lijnen, anders staan de getallen door elkaar
        for (int s : new int[] {50, 100, 200, 500, 1000}) {
            if (h * step / Math.max(1, rangeHi - rangeLo) >= 1.2f * label.getTextSize()) break;
            step = Math.max(step, s);
        }
        plotLeft = left;
        plotW = w;
        final float span = viewTo - viewFrom;
        xStart = left + ((first - WaterData.NOW_SLOT) / (float) sph - viewFrom) * w / span;
        xStep = w / (span * sph);

        // Rasterlijnen en labels links
        label.setTextAlign(Paint.Align.RIGHT);
        label.setColor(Theme.DIM);
        Paint.FontMetrics fm = label.getFontMetrics();
        // In getoonde waarden (cm ALAT of NAP), zodat de labels ronde getallen zijn
        for (int v = (int) Math.ceil((rangeLo + shift) / step) * step; v - shift <= rangeHi; v += step) {
            float y = yFor(v - shift, rangeLo, rangeHi, top, h);
            grid.setColor(v == 0 ? Theme.ZERO : Theme.GRID);
            canvas.drawLine(left, y, right, y, grid);
            canvas.drawText(Format.signed(v), left - 8 * dp, y - (fm.ascent + fm.descent) / 2, label);
        }

        // Toekomst iets lichter
        float nowX = xStart + nowIndex * xStep;
        fill.setShader(null);
        fill.setColor(0x0AFFFFFF);
        if (nowX < right) canvas.drawRect(Math.max(left, nowX), top, right, bottom, fill);
        canvas.save();
        canvas.clipRect(left, top - 10 * dp, right, bottom);

        if (valid) {
            // Grenslijnen: het eigen niveau altijd, grenzen van Rijkswaterstaat alleen binnen bereik
            Paint.FontMetrics sm = small.getFontMetrics();
            small.setTextAlign(Paint.Align.RIGHT);
            for (LevelLine l : levelLines) {
                if (!l.always && !(l.value > rangeLo && l.value < rangeHi)) continue;
                float y = yFor(l.value, rangeLo, rangeHi, top, h);
                int col = l.dim ? (l.color & 0x00FFFFFF) | 0xBF000000 : l.color;
                line.setColor(col);
                line.setStrokeWidth((l.dim ? 1.5f : 2f) * dp);
                line.setStrokeCap(Paint.Cap.BUTT);
                line.setPathEffect(new DashPathEffect(new float[] {6 * dp, 4 * dp}, 0));
                canvas.drawLine(left, y, right, y, line);
                small.setColor(l.color);
                if (y - 16 * dp < top) canvas.drawText(l.text, right - 4 * dp, y + 2 * dp - sm.ascent, small);
                else canvas.drawText(l.text, right - 4 * dp, y - 2 * dp - sm.descent, small);
            }

            // Astronomisch: gestippeld
            line.setPathEffect(new DashPathEffect(new float[] {5 * dp, 5 * dp}, 0));
            line.setStrokeCap(Paint.Cap.BUTT);
            line.setStrokeWidth(2 * dp);
            line.setColor(Theme.ASTRO);
            drawSeries(canvas, WaterData.ASTRONOMISCH, first, 0, count - 1, rangeLo, rangeHi, top, h);
            line.setPathEffect(null);
            line.setStrokeCap(Paint.Cap.ROUND);

            // Verwachting dun, half zo breed als de meting: zo verschillen ze ook zonder kleur.
            // Verleden nog dunner en doorschijnend, toekomst vol
            final int nowI = Math.max(0, Math.min(count - 1, nowIndex));
            line.setColor((Theme.FCST & 0x00FFFFFF) | 0x99000000);
            line.setStrokeWidth(1.5f * dp);
            if (nowIndex > 0) drawSeries(canvas, WaterData.VERWACHTING, first, 0, nowI, rangeLo, rangeHi, top, h);
            line.setColor(Theme.FCST);
            line.setStrokeWidth(2 * dp);
            if (nowIndex < count - 1)
                drawSeries(canvas, WaterData.VERWACHTING, first, nowI, count - 1, rangeLo, rangeHi, top, h);

            // Meting met vervaagd vlak
            fill.setShader(new LinearGradient(0, top, 0, bottom, (Theme.MEAS & 0x00FFFFFF) | 0x5A000000,
                    Theme.MEAS & 0x00FFFFFF, Shader.TileMode.CLAMP));
            drawArea(canvas, first, count, rangeLo, rangeHi, top, h, bottom);
            fill.setShader(null);
            line.setColor(Theme.MEAS);
            line.setStrokeWidth(4 * dp);
            drawSeries(canvas, WaterData.METING, first, 0, count - 1, rangeLo, rangeHi, top, h);

            // Voorbij de gehaalde grens: de lijnen houden hun eigen kleur (blauw = gemeten,
            // oranje = verwachting) en het vlak tussen lijn en grens krijgt de kleur van de grens.
            // Zo blijft zichtbaar welke lijn het is, en waar hij de grens passeert.
            if (activeLevel != Integer.MIN_VALUE) {
                float ly = yFor(activeLevel, rangeLo, rangeHi, top, h);
                canvas.save();
                if (activeLow) canvas.clipRect(left, ly, right, bottom + 4 * dp);
                else canvas.clipRect(left, top - 4 * dp, right, ly);
                fill.setColor((activeColor & 0x00FFFFFF) | 0x73000000);  // 45 %
                canvas.drawPath(band(WaterData.METING, first, 0, count - 1, ly, rangeLo, rangeHi, top, h), fill);
                if (nowIndex < count - 1) {
                    canvas.drawPath(band(WaterData.VERWACHTING, first, Math.max(0, nowIndex), count - 1, ly,
                            rangeLo, rangeHi, top, h), fill);
                    line.setColor(Theme.FCST);
                    line.setStrokeWidth(2 * dp);
                    drawSeries(canvas, WaterData.VERWACHTING, first, Math.max(0, nowIndex), count - 1, rangeLo, rangeHi, top, h);
                }
                line.setColor(Theme.MEAS);
                line.setStrokeWidth(4 * dp);
                drawSeries(canvas, WaterData.METING, first, 0, count - 1, rangeLo, rangeHi, top, h);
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
                float x = xStart + (last - first) * xStep;
                float y = yFor(data.lastMeasurement, rangeLo, rangeHi, top, h);
                dot.setColor((Theme.MEAS & 0x00FFFFFF) | 0x40000000);
                canvas.drawCircle(x, y, 9 * dp, dot);
                dot.setColor(Theme.TEXT);
                canvas.drawCircle(x, y, 5 * dp, dot);
            }
        }

        // Cursor: lijn met punten op de reeksen; het getal en de legenda horen hierbij
        int cs = cursorLineSlot();
        if (valid && cs >= 0) {
            float x = xStart + (cs - first) * xStep;
            line.setColor(0xCCEAF2F6);
            line.setStrokeWidth(Math.max(1, 1.5f * dp));
            canvas.drawLine(x, top - 4 * dp, x, bottom, line);
            int[] cols = {Theme.MEAS, Theme.FCST, Theme.ASTRO};
            // In het gemeten verleden geen punt op de verwachting: daar geldt de meting
            boolean measured = data.isMeasuredPast(cs) && data.measuredAt(cs) != WaterData.NO_VALUE;
            for (int s2 = WaterData.SERIES_COUNT - 1; s2 >= 0; --s2) {
                if (s2 == WaterData.VERWACHTING && measured) continue;
                int v = s2 == WaterData.METING ? data.measuredAt(cs) : data.valueAt(s2, cs);
                if (v == WaterData.NO_VALUE) continue;
                dot.setColor(cols[s2]);
                canvas.drawCircle(x, yFor(v, rangeLo, rangeHi, top, h), 4.5f * dp, dot);
            }
        }
        canvas.restore();

        // Schaal aan de zijkanten: hoe ver de grafiek terug en vooruit reikt ("−12 uur")
        float[] edgeRoom = {14 * dp, 14 * dp};
        if (valid) {
            label.setColor(Theme.LEG);
            for (int k = 0; k < 2; ++k) {
                String txt = Format.reach(k == 0 ? viewFrom : viewTo);
                edgeRoom[k] = label.measureText(txt) + 22 * dp;  // geen uurlabel er vlak naast
                label.setTextAlign(k == 0 ? Paint.Align.LEFT : Paint.Align.RIGHT);
                canvas.drawText(txt, k == 0 ? left - 4 * dp : right + 4 * dp, bottom + 8 * dp - fm.ascent, label);
            }
            label.setColor(Theme.DIM);
        }

        // Uurlabels onder de grafiek
        if (valid) {
            // Kleinste stap (in uren) waarbij de labels elkaar niet raken
            float perHour = w / span;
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
            boolean showDay = span > 20 || viewFrom < -12 || viewTo > 12;
            Calendar cal = Calendar.getInstance(TimeZone.getDefault());
            label.setTextAlign(Paint.Align.CENTER);
            grid.setColor(Theme.ZERO);
            for (long t = (start / 3600 + 1) * 3600; t <= end; t += 3600) {
                cal.setTimeInMillis(t * 1000L);
                int hour = cal.get(Calendar.HOUR_OF_DAY);
                if (hour % hourStep != 0) continue;
                float x = left + (float) (t - start) * w / (end - start);
                if (x < left + edgeRoom[0] || x > right - edgeRoom[1]) continue;
                canvas.drawLine(x, bottom, x, bottom + 5 * dp, grid);
                String txt = hour == 0 && showDay ? Format.days()[cal.get(Calendar.DAY_OF_WEEK) - 1] + " "
                        + cal.get(Calendar.DAY_OF_MONTH) : String.format(Locale.ROOT, "%02d:00", hour);
                canvas.drawText(txt, x, bottom + 8 * dp - fm.ascent, label);
            }
        }

        // Knop "↺ Nu" zodra het venster verschoven/gezoomd is of de cursor geplaatst
        if (showNow()) {
            String txt = "↺ " + L.t("Nu");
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


    private static float yFor(int value, float lo, float hi, float top, float h) {
        return top + h - (value - lo) * h / (hi - lo);
    }

    private void drawSeries(Canvas canvas, int s, int first, int from, int to, float lo, float hi, float top, float h) {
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

    /** Vlak tussen een reeks en de grenslijn op hoogte ly (wordt geknipt op de kant voorbij de grens). */
    private Path band(int s, int first, int from, int to, float ly, float lo, float hi, float top, float h) {
        Path p = new Path();
        boolean open = false;
        float lastX = 0;
        for (int i = from; i <= to; ++i) {
            int v = data.values[s][first + i];
            if (v == WaterData.NO_VALUE) {
                if (open) {
                    p.lineTo(lastX, ly);
                    p.close();
                    open = false;
                }
                continue;
            }
            float x = xStart + i * xStep, y = yFor(v, lo, hi, top, h);
            if (!open) {
                p.moveTo(x, ly);
                open = true;
            }
            p.lineTo(x, y);
            lastX = x;
        }
        if (open) {
            p.lineTo(lastX, ly);
            p.close();
        }
        return p;
    }

    private void drawArea(Canvas canvas, int first, int count, float lo, float hi, float top, float h, float bottom) {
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
