package io.github.docnl.waterstand;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Handler;
import android.os.Looper;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.TextUtils;
import android.text.style.ForegroundColorSpan;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.DatePicker;
import android.widget.FrameLayout;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Date;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.TimeZone;
import java.util.concurrent.Executor;

/**
 * Getijkalender over het hele scherm: per maand het getijverschil per dag, springtij en doodtij,
 * maanfasen, en per dag de hoog- en laagwatertijden. Tik op de maandnaam om een datum te kiezen;
 * "Dag bekijken" toont de getijlijn van één dag met zon en maan. Zelfde opzet als
 * GetijKalenderView.swift van de iOS-app.
 */
final class KalenderScreen extends FrameLayout {
    interface Host {
        void close();

        void style(AlertDialog d);

        /** Meetpunt kiezen (lijst of kaart); de app roept daarna {@link #setStation} aan. */
        void pickStation();
    }

    /**
     * Meetpunt met astronomisch getij voor de kalender van {@code st}: het meetpunt zelf, of (bij een
     * getijpunt zonder eigen astronomisch getij) het dichtstbijzijnde Nederlandse punt binnen 15 km
     * met dezelfde hoogtemaat, zoals de app dat ook voor de grafiek doet.
     */
    static Stations.Station bron(Stations.Station st) {
        if (st == null || !st.isNl()) return null;
        if (st.has(Stations.A)) return st;
        if (!st.has(Stations.T)) return null;
        for (Stations.Station other : Stations.byDistance(st.lat, st.lon)) {
            if (other == st || !other.has(Stations.A) || !other.isNl()
                    || other.has(Stations.M) != st.has(Stations.M)) continue;
            if (Stations.distanceKm(st.lat, st.lon, other) > Rws.FALLBACK_KM) break;
            return other;
        }
        return null;
    }

    /** Waarom er geen getijkalender en getijverschil zijn, voor het in de app gekozen meetpunt. */
    static String geenGetij(Stations.Station st) {
        if (st == null) return L.t("Kies eerst een meetpunt.");
        if (!st.isNl()) return L.t("De getijkalender en het getijverschil zijn er alleen voor Nederlandse meetpunten.");
        return L.t("Geen astronomisch getij voor dit meetpunt.");
    }

    private static final int PANEL = 0xFF0C1C28;
    private static final Object LOADING = new Object(), NONE = new Object(), FAILED = new Object();

    private final Host host;
    private final Executor executor;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final float dp;

    private String code;
    private boolean msl;
    private String naam, unit;
    /** Tekst als er geen astronomisch getij is (code is null). */
    private String geenGetij;
    /** Opgeteld bij elke getoonde hoogte: NAP boven ALAT als de hoogte t.o.v. ALAT aan staat, anders 0. */
    private int shift;
    private double lat, lon;
    /** Telt op bij elk ander meetpunt, zodat late antwoorden van het vorige meetpunt vervallen. */
    private int gen;
    private final long today;

    private int year, month;  // month 1..12
    private long selected;
    /** Per maand ("2027-1"): een GetijKalender.Month, of LOADING/NONE/FAILED. */
    private final Map<String, Object> states = new HashMap<>();
    private int[] curve;
    private long curveFor;
    private boolean curveFailed;

    private final ScrollView monthView, dayView;
    private final TextView monthTitle, status, legendText;
    private final MonthGrid grid;
    private final LinearLayout card;
    private final TextView dayTitle, dayName, sub;
    private final LinearLayout dayBody;

    KalenderScreen(Context c, Host host, Executor executor, Stations.Station station, Stations.Station gekozen, long now) {
        super(c);
        this.host = host;
        this.executor = executor;
        dp = c.getResources().getDisplayMetrics().density;
        assign(station, gekozen);
        Calendar cal = Calendar.getInstance();
        cal.setTimeInMillis(now * 1000L);
        today = startOfDay(cal);
        selected = today;
        year = cal.get(Calendar.YEAR);
        month = cal.get(Calendar.MONTH) + 1;
        setBackgroundColor(Theme.BG);
        setClickable(true);

        // ---- Maandoverzicht
        monthView = new SwipeScroll(c, new Swipe() {
            @Override
            public void swipe(int dir) {
                shiftMonth(dir);
            }
        });
        addView(monthView, new LayoutParams(-1, -1));
        LinearLayout col = new LinearLayout(c);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(px(16), px(8), px(16), px(20));
        monthView.addView(col);

        LinearLayout head = new LinearLayout(c);
        head.setGravity(Gravity.CENTER_VERTICAL);
        TextView title = text(26, Theme.TEXT, true);
        title.setText(L.t("Getijkalender"));
        head.addView(title, new LinearLayout.LayoutParams(0, -2, 1f));
        head.addView(Sluitknop.knop(c, new OnClickListener() {
            @Override
            public void onClick(View v) {
                KalenderScreen.this.host.close();
            }
        }), new LinearLayout.LayoutParams(px(Sluitknop.MAAT), px(Sluitknop.MAAT)));
        col.addView(head);
        // Naam van het meetpunt met pijltje: tik om een ander meetpunt te kiezen
        sub = text(21, Theme.TEXT, true);
        stationButton(sub);
        col.addView(sub, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout nav = new LinearLayout(c);
        nav.setGravity(Gravity.CENTER_VERTICAL);
        nav.setPadding(0, px(14), 0, 0);
        nav.addView(navButton("‹", L.t("Vorige maand"), new OnClickListener() {
            @Override
            public void onClick(View v) {
                shiftMonth(-1);
            }
        }), new LinearLayout.LayoutParams(px(44), px(44)));
        monthTitle = text(19, Theme.TEXT, true);
        monthTitle.setGravity(Gravity.CENTER);
        monthTitle.setMinHeight(px(44));
        monthTitle.setContentDescription(L.t("Kies een datum"));
        monthTitle.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                pickDate();
            }
        });
        nav.addView(monthTitle, new LinearLayout.LayoutParams(0, -2, 1f));
        nav.addView(navButton("›", L.t("Volgende maand"), new OnClickListener() {
            @Override
            public void onClick(View v) {
                shiftMonth(1);
            }
        }), new LinearLayout.LayoutParams(px(44), px(44)));
        col.addView(nav);

        grid = new MonthGrid(c);
        LinearLayout.LayoutParams glp = new LinearLayout.LayoutParams(-1, -2);
        glp.topMargin = px(10);
        col.addView(grid, glp);

        status = text(14, Theme.DIM, false);
        status.setPadding(0, px(10), 0, 0);
        status.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                if (states.get(key(year, month)) == FAILED) loadShown();
            }
        });
        col.addView(status);
        legendText = text(12, Theme.STN, false);
        legendText.setPadding(0, px(10), 0, 0);
        legendText.setLineSpacing(0, 1.2f);
        col.addView(legendText);

        card = new LinearLayout(c);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setPadding(px(16), px(12), px(16), px(4));
        card.setBackground(rounded(PANEL, 16));
        LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(-1, -2);
        clp.topMargin = px(14);
        col.addView(card, clp);

        // ---- Dag
        dayView = new SwipeScroll(c, new Swipe() {
            @Override
            public void swipe(int dir) {
                shiftDay(dir);
            }
        });
        dayView.setVisibility(GONE);
        addView(dayView, new LayoutParams(-1, -1));
        LinearLayout dcol = new LinearLayout(c);
        dcol.setOrientation(LinearLayout.VERTICAL);
        dcol.setPadding(px(16), px(8), px(16), px(20));
        dayView.addView(dcol);

        LinearLayout top = new LinearLayout(c);
        top.setGravity(Gravity.CENTER_VERTICAL);
        TextView back = text(16, Theme.MEAS, false);
        back.setText("‹  " + L.t("Kalender"));
        back.setMinHeight(px(44));
        back.setGravity(Gravity.CENTER_VERTICAL);
        back.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                showMonth();
            }
        });
        top.addView(back, new LinearLayout.LayoutParams(0, -2, 1f));
        ImageButton pick = new ImageButton(c);
        pick.setImageResource(R.drawable.ic_calendar);
        pick.setColorFilter(Theme.GEAR);
        pick.setBackground(rounded(Theme.BTN, 12));
        pick.setPadding(px(10), px(10), px(10), px(10));
        pick.setContentDescription(L.t("Kies een datum"));
        pick.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                pickDate();
            }
        });
        top.addView(pick, new LinearLayout.LayoutParams(px(44), px(44)));
        top.addView(new View(c), new LinearLayout.LayoutParams(px(8), 1));
        top.addView(Sluitknop.knop(c, new OnClickListener() {
            @Override
            public void onClick(View v) {
                KalenderScreen.this.host.close();
            }
        }), new LinearLayout.LayoutParams(px(Sluitknop.MAAT), px(Sluitknop.MAAT)));
        dcol.addView(top);

        LinearLayout dnav = new LinearLayout(c);
        dnav.setGravity(Gravity.CENTER_VERTICAL);
        dnav.setPadding(0, px(8), 0, 0);
        dnav.addView(navButton("‹", L.t("Vorige dag"), new OnClickListener() {
            @Override
            public void onClick(View v) {
                shiftDay(-1);
            }
        }), new LinearLayout.LayoutParams(px(44), px(44)));
        LinearLayout mid = new LinearLayout(c);
        mid.setOrientation(LinearLayout.VERTICAL);
        mid.setGravity(Gravity.CENTER);
        dayTitle = text(18, Theme.TEXT, true);
        dayTitle.setGravity(Gravity.CENTER);
        dayTitle.setSingleLine(true);
        autoSize(dayTitle, 12, 18);
        mid.addView(dayTitle, new LinearLayout.LayoutParams(-1, sp(26)));
        dayName = text(13, Theme.STN, false);
        dayName.setGravity(Gravity.CENTER);
        dayName.setSingleLine(true);
        dayName.setEllipsize(TextUtils.TruncateAt.END);
        stationButton(dayName);
        mid.addView(dayName, new LinearLayout.LayoutParams(-1, -2));
        dnav.addView(mid, new LinearLayout.LayoutParams(0, -2, 1f));
        dnav.addView(navButton("›", L.t("Volgende dag"), new OnClickListener() {
            @Override
            public void onClick(View v) {
                shiftDay(1);
            }
        }), new LinearLayout.LayoutParams(px(44), px(44)));
        dcol.addView(dnav);
        dayBody = new LinearLayout(c);
        dayBody.setOrientation(LinearLayout.VERTICAL);
        dcol.addView(dayBody);

        showStationName();
        refresh();
        loadShown();
    }

    private void assign(Stations.Station station, Stations.Station gekozen) {
        code = station != null ? station.code : null;
        msl = station != null && station.has(Stations.M);
        naam = station != null ? station.naam : gekozen != null ? gekozen.naam : L.t("Meetpunt kiezen");
        geenGetij = geenGetij(gekozen);
        lat = station != null ? station.lat : 52.0;
        lon = station != null ? station.lon : 4.3;
        int alat = Alat.offsetAlsAan(getContext(), station);
        shift = alat != Alat.NONE ? alat : 0;
        unit = alat != Alat.NONE ? "cm ALAT" : msl ? "cm MSL" : "cm NAP";
    }

    /** Ander meetpunt: de gekozen datum blijft staan, maanden en daglijn worden opnieuw opgehaald. */
    void setStation(Stations.Station station, Stations.Station gekozen) {
        String old = code;
        assign(station, gekozen);
        showStationName();
        if (old != null && old.equals(code)) return;
        gen++;
        states.clear();
        curve = null;
        curveFor = 0;
        curveFailed = false;
        refresh();
        if (dayView.getVisibility() == VISIBLE) refreshDay();
        loadShown();
    }

    private void stationButton(TextView t) {
        t.setMinHeight(px(44));
        t.setGravity((t == dayName ? Gravity.CENTER_HORIZONTAL : Gravity.START) | Gravity.CENTER_VERTICAL);
        t.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                host.pickStation();
            }
        });
    }

    private void showStationName() {
        SpannableStringBuilder b = new SpannableStringBuilder();
        b.append(naam);
        b.setSpan(new ForegroundColorSpan(Theme.TEXT), 0, b.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        int d = b.length();
        b.append("\u00A0\u00A0▾");
        b.setSpan(new ForegroundColorSpan(Theme.GEAR), d, b.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        sub.setText(b);
        dayName.setText(b);
        String cd = L.t("Meetpunt: {0}", naam) + ". " + L.t("Kies een ander meetpunt");
        sub.setContentDescription(cd);
        dayName.setContentDescription(cd);
    }

    /** Terug-gebaar: van de dag naar de maand, anders sluiten. */
    void back() {
        if (dayView.getVisibility() == VISIBLE) showMonth();
        else host.close();
    }

    // ---- Datums --------------------------------------------------------------------------------

    private static long startOfDay(Calendar c) {
        Calendar d = (Calendar) c.clone();
        d.set(Calendar.HOUR_OF_DAY, 0);
        d.set(Calendar.MINUTE, 0);
        d.set(Calendar.SECOND, 0);
        d.set(Calendar.MILLISECOND, 0);
        return d.getTimeInMillis() / 1000L;
    }

    private static Calendar cal(long t) {
        Calendar c = Calendar.getInstance();
        c.setTimeInMillis(t * 1000L);
        return c;
    }

    private static String key(int y, int m) {
        return y + "-" + m;
    }

    private int[] monthOf(long start) {
        Calendar c = cal(start);
        return new int[] {c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1};
    }

    private GetijKalender.Month monthData(long start) {
        int[] ym = monthOf(start);
        Object s = states.get(key(ym[0], ym[1]));
        return s instanceof GetijKalender.Month ? (GetijKalender.Month) s : null;
    }

    private GetijKalender.Day day(long start) {
        GetijKalender.Month mo = monthData(start);
        return mo != null ? mo.day(start) : null;
    }

    /** Datum opgemaakt in de taal van de app, met een sjabloon zoals "EEEEdMMMM". */
    private static String format(String template, long t) {
        String pattern = android.text.format.DateFormat.getBestDateTimePattern(L.locale(), template);
        return new SimpleDateFormat(pattern, L.locale()).format(new Date(t * 1000L));
    }

    private void shiftMonth(int k) {
        Calendar c = Calendar.getInstance();
        c.clear();
        c.set(year, month - 1, 1);
        c.add(Calendar.MONTH, k);
        int dayNo = cal(selected).get(Calendar.DAY_OF_MONTH);
        year = c.get(Calendar.YEAR);
        month = c.get(Calendar.MONTH) + 1;
        // Zelfde dagnummer in de nieuwe maand (of de laatste dag)
        c.set(Calendar.DAY_OF_MONTH, Math.min(dayNo, c.getActualMaximum(Calendar.DAY_OF_MONTH)));
        selected = c.getTimeInMillis() / 1000L;
        refresh();
        loadShown();
    }

    private void shiftDay(int k) {
        Calendar c = cal(selected);
        c.add(Calendar.DAY_OF_MONTH, k);
        select(c);
    }

    private void select(Calendar c) {
        selected = startOfDay(c);
        year = c.get(Calendar.YEAR);
        month = c.get(Calendar.MONTH) + 1;
        refresh();
        loadShown();
    }

    // ---- Ophalen ------------------------------------------------------------------------------

    /** De getoonde maand, daarna de volgende (voor "over 3 dagen springtij" aan het eind), en de lijn van de dag. */
    private void loadShown() {
        final int y = year, m = month;
        load(y, m, new Runnable() {
            @Override
            public void run() {
                Calendar c = Calendar.getInstance();
                c.clear();
                c.set(y, m - 1, 1);
                c.add(Calendar.MONTH, 1);
                load(c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, null);
            }
        });
        if (dayView.getVisibility() == VISIBLE) loadCurve();
    }

    private void load(final int y, final int m, final Runnable after) {
        final String k = key(y, m);
        Object s = states.get(k);
        if (s instanceof GetijKalender.Month || s == NONE) {
            if (after != null) after.run();
            return;
        }
        if (s == LOADING) return;
        if (code == null) {
            states.put(k, NONE);
            refresh();
            return;
        }
        states.put(k, LOADING);
        refresh();
        final String code = this.code;
        final boolean msl = this.msl;
        final int g = gen;
        executor.execute(new Runnable() {
            @Override
            public void run() {
                Object result;
                try {
                    GetijKalender.Month mo = GetijKalender.month(code, msl, y, m);
                    result = mo != null ? mo : NONE;
                } catch (Exception e) {
                    result = FAILED;
                }
                final Object r = result;
                handler.post(new Runnable() {
                    @Override
                    public void run() {
                        if (g != gen) return;  // intussen ander meetpunt gekozen
                        states.put(k, r);
                        if (!isAttachedToWindow()) return;
                        refresh();
                        if (r != FAILED && after != null) after.run();
                    }
                });
            }
        });
    }

    private void loadCurve() {
        final long start = selected;
        if (code == null || (curveFor == start && curve != null)) return;
        curve = null;
        curveFailed = false;
        curveFor = start;
        Calendar c = cal(start);
        c.add(Calendar.DAY_OF_MONTH, 1);
        final long end = c.getTimeInMillis() / 1000L;
        final String code = this.code;
        final int g = gen;
        executor.execute(new Runnable() {
            @Override
            public void run() {
                int[] v = null;
                boolean failed = false;
                try {
                    v = GetijKalender.curve(code, start, end);
                } catch (Exception e) {
                    failed = true;
                }
                final int[] values = v;
                final boolean f = failed;
                handler.post(new Runnable() {
                    @Override
                    public void run() {
                        if (curveFor != start || g != gen) return;
                        curve = values;
                        curveFailed = f;
                        if (isAttachedToWindow()) refreshDay();
                    }
                });
            }
        });
    }

    // ---- Springtij en doodtij -----------------------------------------------------------------

    /** "springtij", "doodtij", "morgen springtij" of "over 5 dagen doodtij" (binnen de geladen maanden). */
    private Object[] tag(GetijKalender.Day d) {
        if (d.spring) return new Object[] {L.t("springtij"), Theme.WARN};
        if (d.neap) return new Object[] {L.t("doodtij"), Theme.DOWN};
        List<GetijKalender.Day> days = new ArrayList<>();
        int[] ym = monthOf(d.start);
        for (int k = 0; k <= 1; k++) {
            Calendar c = Calendar.getInstance();
            c.clear();
            c.set(ym[0], ym[1] - 1, 1);
            c.add(Calendar.MONTH, k);
            Object s = states.get(key(c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1));
            if (s instanceof GetijKalender.Month) days.addAll(((GetijKalender.Month) s).days);
        }
        for (GetijKalender.Day next : days) {
            if (next.start <= d.start || !(next.spring || next.neap)) continue;
            int n = (int) Math.round((next.start - d.start) / 86400.0);
            if (n == 1) return new Object[] {next.spring ? L.t("morgen springtij") : L.t("morgen doodtij"), Theme.STN};
            return new Object[] {next.spring ? L.t("over {0} dagen springtij", n) : L.t("over {0} dagen doodtij", n), Theme.STN};
        }
        return null;
    }

    // ---- Weergave maand -----------------------------------------------------------------------

    private void refresh() {
        monthTitle.setText(format("LLLLyyyy", GetijKalender.dayStart(year, month, 0)) + "  ▾");
        monthTitle.setContentDescription(format("LLLLyyyy", GetijKalender.dayStart(year, month, 0)) + ", " + L.t("Kies een datum"));
        grid.requestLayout();
        grid.invalidate();
        Object s = states.get(key(year, month));
        status.setTextColor(Theme.DIM);
        status.setVisibility(VISIBLE);
        if (code == null) {
            status.setText(geenGetij);
        } else if (s == null || s == LOADING) {
            status.setText(L.t("astronomisch getij ophalen…"));
        } else if (s == NONE) {
            status.setText(L.t("Rijkswaterstaat heeft voor deze maand (nog) geen astronomisch getij."));
        } else if (s == FAILED) {
            status.setText(L.t("Ophalen bij Rijkswaterstaat lukte niet. Tik om opnieuw te proberen."));
            status.setTextColor(Theme.ERR);
        } else if (!((GetijKalender.Month) s).tidal()) {
            status.setText(L.t("Hier is nauwelijks getij (gemiddeld {0} cm).", ((GetijKalender.Month) s).mean));
        } else {
            status.setVisibility(GONE);
        }
        if (s instanceof GetijKalender.Month && ((GetijKalender.Month) s).tidal()) {
            SpannableStringBuilder sb = new SpannableStringBuilder(L.t("staafje = getijverschil") + "    ");
            span(sb, L.t("S"), Theme.WARN);
            sb.append(" ").append(L.t("springtij")).append("    ");
            span(sb, L.t("D"), Theme.DOWN);
            sb.append(" ").append(L.t("doodtij"));
            legendText.setText(sb);
            legendText.setVisibility(VISIBLE);
        } else {
            legendText.setVisibility(GONE);
        }
        refreshCard();
        if (dayView.getVisibility() == VISIBLE) refreshDay();
    }

    private void refreshCard() {
        card.removeAllViews();
        GetijKalender.Day d = day(selected);
        if (d == null) {
            card.setVisibility(GONE);
            return;
        }
        card.setVisibility(VISIBLE);
        LinearLayout head = new LinearLayout(getContext());
        head.setGravity(Gravity.BOTTOM);
        TextView t = text(17, Theme.TEXT, true);
        t.setText(format("EEEEdMMMM", d.start));
        head.addView(t, new LinearLayout.LayoutParams(0, -2, 1f));
        Object[] tg = tag(d);
        if (tg != null) {
            TextView tv = text(13, (Integer) tg[1], true);
            tv.setText((String) tg[0]);
            head.addView(tv);
        }
        card.addView(head);
        GetijKalender.Month mo = monthData(d.start);
        if (d.range != GetijKalender.NONE && mo != null && mo.tidal()) {
            TextView r = text(13, Theme.STN, false);
            r.setText(L.t("getijverschil {0} cm (maandgemiddelde {1} cm)", d.range, mo.mean));
            r.setPadding(0, px(2), 0, 0);
            card.addView(r);
        }
        // Alle laagwaters links, alle hoogwaters rechts, elke kolom op volgorde van tijd en allebei
        // bovenaan beginnend (geen trapje met lege vakken)
        List<GetijKalender.Extreme> lows = new ArrayList<>(), highs = new ArrayList<>();
        for (GetijKalender.Extreme e : d.extremes) (e.high ? highs : lows).add(e);
        List<GetijKalender.Extreme[]> rows = new ArrayList<>();
        for (int i = 0; i < Math.max(lows.size(), highs.size()); i++) {
            rows.add(new GetijKalender.Extreme[] {i < lows.size() ? lows.get(i) : null, i < highs.size() ? highs.get(i) : null});
        }
        // In kolommen, zodat LW, HW, tijden en hoogtes onder elkaar staan. Past dat niet (smal scherm,
        // grotere tekst), dan eerst zonder "cm" en anders één kolom op volgorde van tijd.
        int avail = getResources().getDisplayMetrics().widthPixels - px(64);
        int gap = px(8), mid = px(16);
        boolean unit = true;
        int[] w = lwHwWidths(d.extremes, true);
        if (2 * (w[0] + w[1] + w[2] + 2 * gap) + mid > avail) {
            unit = false;
            w = lwHwWidths(d.extremes, false);
        }
        if (2 * (w[0] + w[1] + w[2] + 2 * gap) + mid > avail) {
            rows.clear();
            for (GetijKalender.Extreme e : d.extremes) rows.add(new GetijKalender.Extreme[] {e});
            unit = true;
            w = lwHwWidths(d.extremes, true);
        }
        for (int r = 0; r < rows.size(); r++) {
            LinearLayout row = new LinearLayout(getContext());
            row.setPadding(0, r == 0 ? px(10) : px(6), 0, 0);
            card.addView(row);
            GetijKalender.Extreme[] pair = rows.get(r);
            for (int i = 0; i < pair.length; i++) {
                if (i > 0) row.addView(new View(getContext()), new LinearLayout.LayoutParams(mid, 1));
                GetijKalender.Extreme e = pair[i];
                if (e == null) {
                    row.addView(new View(getContext()), new LinearLayout.LayoutParams(w[0] + w[1] + w[2] + 2 * gap, 1));
                    continue;
                }
                TextView[] parts = lwHwParts(e, unit);
                for (int k = 0; k < 3; k++) {
                    LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(w[k], -2);
                    if (k < 2) lp.rightMargin = gap;
                    row.addView(parts[k], lp);
                }
            }
        }
        if (!d.extremes.isEmpty()) {
            TextView maat = text(12, Theme.STN, false);
            maat.setText(L.t("Astronomisch getij, zonder wind en afvoer") + " (" + this.unit.replace(' ', '\u00A0') + ")");
            maat.setPadding(0, px(6), 0, 0);
            card.addView(maat);
        }
        TextView open = text(15, Theme.MEAS, true);
        open.setText(L.t("Dag bekijken") + "  ›");
        open.setGravity(Gravity.CENTER_VERTICAL | Gravity.END);
        open.setMinHeight(px(44));
        open.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                showDay();
            }
        });
        card.addView(open, new LinearLayout.LayoutParams(-1, -2));
    }

    // ---- Dag ---------------------------------------------------------------------------------

    private void showDay() {
        dayView.setVisibility(VISIBLE);
        monthView.setVisibility(GONE);
        dayView.scrollTo(0, 0);
        refreshDay();
        loadCurve();
    }

    private void showMonth() {
        dayView.setVisibility(GONE);
        monthView.setVisibility(VISIBLE);
        refresh();
    }

    private void refreshDay() {
        Context c = getContext();
        dayTitle.setText(format("EEEEdMMMMyyyy", selected));
        dayBody.removeAllViews();
        GetijKalender.Day d = day(selected);
        long mid = selected + 12 * 3600;
        TimeZone tz = TimeZone.getDefault();
        Astro.RiseSet sun = Astro.sun(mid, lat, lon, tz);
        Astro.RiseSet moon = Astro.moon(mid, lat, lon, tz);
        double phase = WaterData.moonPhase(mid);

        if (d != null) {
            // Pillen: springtij/doodtij en getijverschil
            LinearLayout pills = new LinearLayout(c);
            pills.setPadding(0, px(12), 0, 0);
            pills.setGravity(Gravity.CENTER_VERTICAL);
            Object[] tg = tag(d);
            if (tg != null) pills.addView(pill((String) tg[0], (Integer) tg[1], true));
            GetijKalender.Month mo = monthData(d.start);
            if (d.range != GetijKalender.NONE && mo != null && mo.tidal()) {
                TextView r = pill(L.t("getijverschil {0} cm", d.range) + " " + Format.DOT + " " + L.t("gemiddeld {0} cm", mo.mean),
                        Theme.LEG, false);
                r.setGravity(Gravity.CENTER_VERTICAL);
                // Past de tekst niet naast de andere, dan iets kleiner, en anders eronder
                float ruimte = getResources().getDisplayMetrics().widthPixels - px(32) - px(20);
                if (tg != null) {
                    TextView tp = (TextView) pills.getChildAt(0);
                    ruimte -= tp.getPaint().measureText(tp.getText().toString()) + px(20) + px(8);
                }
                if (r.getPaint().measureText(r.getText().toString()) * 11 / 13 <= ruimte) {
                    if (tg != null) pills.addView(new View(c), new LinearLayout.LayoutParams(px(8), 1));
                    autoSize(r, 10, 13);
                    pills.addView(r, new LinearLayout.LayoutParams(0, sp(28), 1f));
                } else {
                    pills.setOrientation(LinearLayout.VERTICAL);
                    pills.setGravity(Gravity.START);
                    r.setSingleLine(false);
                    LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-2, -2);
                    if (tg != null) rl.topMargin = px(8);
                    pills.addView(r, rl);
                }
            }
            if (pills.getChildCount() > 0) dayBody.addView(pills);

            // Getijlijn
            LinearLayout chartBox = panel(12, 12);
            DayChart chart = new DayChart(c, d, curveFor == d.start ? curve : null, sun, MainActivity.nowMs() / 1000L);
            StringBuilder desc = new StringBuilder();
            for (GetijKalender.Extreme e : d.extremes) {
                if (desc.length() > 0) desc.append("; ");
                desc.append(e.high ? L.t("hoogwater") : L.t("laagwater")).append(" ").append(Format.clock(e.t))
                        .append(", ").append(e.cm + shift).append(" ").append(unit);
            }
            chart.setContentDescription(desc);
            chartBox.addView(chart, new LinearLayout.LayoutParams(-1, px(190)));
            SpannableStringBuilder lg = new SpannableStringBuilder(unit + ", " + L.t("astronomisch") + "    " + L.t("donker = nacht"));
            if (curveFailed && curveFor == d.start) {
                lg.append("    ");
                span(lg, L.t("lijn niet opgehaald"), Theme.ERR);
            }
            TextView lgv = text(12, Theme.STN, false);
            lgv.setText(lg);
            lgv.setPadding(px(4), px(4), 0, 0);
            chartBox.addView(lgv);
            addSpaced(chartBox);

            // Hoog- en laagwater
            if (!d.extremes.isEmpty()) {
                LinearLayout list = panel(16, 6);
                // Grote letters op een smal scherm: eerst zonder eenheid (die staat onder de grafiek),
                // en als dat nog niet past met HW en LW in plaats van hoogwater en laagwater
                int ruimte = getResources().getDisplayMetrics().widthPixels - px(64) - px(24);
                boolean voluit = true, eenheid = true;
                if (lijstBreedte(d, true, true) > ruimte) eenheid = false;
                if (lijstBreedte(d, voluit, eenheid) > ruimte) voluit = false;
                int soortBreedte = Math.max(px(92), soortBreedte(voluit) + px(8));
                if (soortBreedte + lijstBreedte(d, voluit, eenheid) - soortBreedte(voluit) > ruimte) {
                    soortBreedte = soortBreedte(voluit) + px(8);
                }
                for (int i = 0; i < d.extremes.size(); i++) {
                    GetijKalender.Extreme e = d.extremes.get(i);
                    LinearLayout r = new LinearLayout(c);
                    r.setGravity(Gravity.CENTER_VERTICAL);
                    TextView w = text(13, e.high ? Theme.MEAS : Theme.LEG, true);
                    w.setText(soort(e.high, voluit));
                    w.setContentDescription(soort(e.high, true));
                    r.addView(w, new LinearLayout.LayoutParams(soortBreedte, -2));
                    TextView tm = text(17, Theme.TEXT, false);
                    tm.setText(Format.clock(e.t));
                    r.addView(tm, new LinearLayout.LayoutParams(0, -2, 1f));
                    TextView h = text(17, Theme.STN, false);
                    h.setText(Format.signed(e.cm + shift) + (eenheid ? " " + unit : ""));
                    r.addView(h);
                    r.setMinimumHeight(px(38));
                    list.addView(r, new LinearLayout.LayoutParams(-1, -2));
                    if (i < d.extremes.size() - 1) {
                        View line = new View(c);
                        line.setBackgroundColor(Theme.GRID);
                        list.addView(line, new LinearLayout.LayoutParams(-1, Math.max(1, px(1))));
                    }
                }
                addSpaced(list);
            }
        } else {
            int[] ym = monthOf(selected);
            Object s = states.get(key(ym[0], ym[1]));
            TextView miss = text(14, Theme.DIM, false);
            miss.setGravity(Gravity.CENTER);
            miss.setMinHeight(px(120));
            if (code == null) {
                miss.setText(geenGetij);
            } else if (s == NONE) {
                miss.setText(L.t("Rijkswaterstaat heeft voor deze datum (nog) geen astronomisch getij."));
            } else if (s == FAILED) {
                miss.setText(L.t("Ophalen bij Rijkswaterstaat lukte niet."));
                miss.setTextColor(Theme.ERR);
            } else {
                miss.setText(L.t("astronomisch getij ophalen…"));
            }
            dayBody.addView(miss, new LinearLayout.LayoutParams(-1, -2));
        }

        // Zon en maan
        LinearLayout sm = panel(16, 12);
        String dash = "–";
        SpannableStringBuilder s1 = new SpannableStringBuilder();
        span(s1, "☀  ", Theme.WARN);
        span(s1, L.t("zon op") + " ", Theme.STN);
        s1.append(sun.rise != 0 ? Format.clock(sun.rise) : dash);
        span(s1, " " + Format.DOT + " " + L.t("onder") + " ", Theme.STN);
        s1.append(sun.set != 0 ? Format.clock(sun.set) : dash);
        TextView sunT = text(15, Theme.TEXT, false);
        sunT.setText(s1);
        sm.addView(sunT);
        LinearLayout mr = new LinearLayout(c);
        mr.setGravity(Gravity.CENTER_VERTICAL);
        mr.setPadding(0, px(8), 0, 0);
        MoonView mv = new MoonView(c);
        mv.setPhase(phase);
        LinearLayout.LayoutParams mlp = new LinearLayout.LayoutParams(px(16), px(16));
        mlp.rightMargin = px(8);
        mr.addView(mv, mlp);
        SpannableStringBuilder s2 = new SpannableStringBuilder();
        span(s2, L.t("maan op") + " ", Theme.STN);
        s2.append(moon.rise != 0 ? Format.clock(moon.rise) : dash);
        span(s2, " " + Format.DOT + " " + L.t("onder") + " ", Theme.STN);
        s2.append(moon.set != 0 ? Format.clock(moon.set) : dash);
        span(s2, " " + Format.DOT + " " + L.t("{0}% verlicht", Math.round(WaterData.moonIllumination(phase) * 100)), Theme.STN);
        TextView moonT = text(15, Theme.TEXT, false);
        moonT.setText(s2);
        mr.addView(moonT, new LinearLayout.LayoutParams(0, -2, 1f));
        sm.addView(mr);
        addSpaced(sm);

        TextView note = text(12, Theme.STN, false);
        note.setText(L.t("Astronomisch getij van Rijkswaterstaat: alleen de invloed van zon en maan. Wind en rivierafvoer kunnen de echte waterstand tientallen centimeters hoger of lager maken."));
        note.setPadding(0, px(12), 0, 0);
        dayBody.addView(note);
    }

    private static String soort(boolean hoog, boolean voluit) {
        return voluit ? (hoog ? L.t("hoogwater") : L.t("laagwater")) : (hoog ? L.t("HW") : L.t("LW"));
    }

    private int soortBreedte(boolean voluit) {
        Paint p = text(13, 0, true).getPaint();
        return (int) Math.ceil(Math.max(p.measureText(soort(true, voluit)), p.measureText(soort(false, voluit))));
    }

    /** Breedte van soort, tijd en hoogte naast elkaar in de lijst van een dag, zonder tussenruimte. */
    private int lijstBreedte(GetijKalender.Day d, boolean voluit, boolean eenheid) {
        Paint p = text(17, 0, false).getPaint();
        float hoogte = 0;
        for (GetijKalender.Extreme e : d.extremes) {
            hoogte = Math.max(hoogte, p.measureText(Format.signed(e.cm + shift) + (eenheid ? " " + unit : "")));
        }
        return soortBreedte(voluit) + (int) Math.ceil(p.measureText("00:00") + hoogte);
    }

    private void addSpaced(View v) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.topMargin = px(12);
        dayBody.addView(v, lp);
    }

    private LinearLayout panel(int padH, int padV) {
        LinearLayout p = new LinearLayout(getContext());
        p.setOrientation(LinearLayout.VERTICAL);
        p.setPadding(px(padH), px(padV), px(padH), px(padV));
        p.setBackground(rounded(PANEL, 16));
        return p;
    }

    private TextView pill(String s, int color, boolean bold) {
        TextView t = text(13, color, bold);
        t.setText(s);
        t.setSingleLine(true);
        t.setEllipsize(TextUtils.TruncateAt.END);
        t.setPadding(px(10), px(5), px(10), px(5));
        t.setBackground(rounded(PANEL, 14));
        return t;
    }

    // ---- Datum kiezen --------------------------------------------------------------------------

    /** Kalendertje: een dag aantikken (of Vandaag) kiest hem meteen; het kruisje sluit zonder te kiezen. */
    private void pickDate() {
        Context c = getContext();
        LinearLayout box = new LinearLayout(c);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setGravity(Gravity.CENTER_HORIZONTAL);
        final DatePicker dp1 = new DatePicker(c);
        box.addView(dp1, new LinearLayout.LayoutParams(-2, -2));
        TextView todayBtn = text(16, Theme.MEAS, true);
        todayBtn.setText(L.t("Vandaag"));
        todayBtn.setGravity(Gravity.CENTER);
        todayBtn.setMinHeight(px(44));
        todayBtn.setPadding(px(16), 0, px(16), px(8));
        box.addView(todayBtn, new LinearLayout.LayoutParams(-2, -2));
        ScrollView sv = new ScrollView(c);
        sv.addView(box);
        final AlertDialog d = Sluitknop.dialoog(new AlertDialog.Builder(c, android.R.style.Theme_Material_Dialog_Alert)
                .setView(sv), c, L.t("Kies een datum"));
        final Calendar sel = cal(selected);
        dp1.init(sel.get(Calendar.YEAR), sel.get(Calendar.MONTH), sel.get(Calendar.DAY_OF_MONTH),
                new DatePicker.OnDateChangedListener() {
                    @Override
                    public void onDateChanged(DatePicker v, int y, int m, int dd) {
                        // Alleen een ander jaar gekozen (zelfde maand en dag): nog niet sluiten
                        if (m == sel.get(Calendar.MONTH) && dd == sel.get(Calendar.DAY_OF_MONTH)
                                && y != sel.get(Calendar.YEAR)) {
                            sel.set(Calendar.YEAR, y);
                            return;
                        }
                        Calendar ch = Calendar.getInstance();
                        ch.clear();
                        ch.set(y, m, dd);
                        d.dismiss();
                        select(ch);
                    }
                });
        todayBtn.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                d.dismiss();
                select(cal(today));
            }
        });
        host.style(d);
    }

    // ---- Hulpjes ------------------------------------------------------------------------------

    /** Soort, tijd en hoogte van één hoog- of laagwater, elk een eigen tekst voor de kolommen. */
    private TextView[] lwHwParts(GetijKalender.Extreme e, boolean unit) {
        TextView kind = text(13, e.high ? Theme.MEAS : Theme.LEG, true);
        kind.setText(e.high ? L.t("HW") : L.t("LW"));
        kind.setContentDescription(e.high ? L.t("hoogwater") : L.t("laagwater"));
        TextView time = text(16, Theme.TEXT, false);
        time.setText(Format.clock(e.t));
        TextView cm = text(16, Theme.STN, false);
        cm.setText(Format.signed(e.cm + shift) + (unit ? " cm" : ""));
        cm.setGravity(Gravity.END);
        for (TextView t : new TextView[] {kind, time, cm}) {
            t.setMaxLines(1);
            t.setFontFeatureSettings("tnum");
        }
        return new TextView[] {kind, time, cm};
    }

    /** Breedte van elke kolom (soort, tijd, hoogte): de breedste van de dag, plus een beetje speling. */
    private int[] lwHwWidths(List<GetijKalender.Extreme> extremes, boolean unit) {
        int[] w = new int[3];
        for (GetijKalender.Extreme e : extremes) {
            TextView[] parts = lwHwParts(e, unit);
            for (int k = 0; k < 3; k++) {
                int m = (int) Math.ceil(parts[k].getPaint().measureText(parts[k].getText().toString())) + px(2);
                w[k] = Math.max(w[k], m);
            }
        }
        return w;
    }

    private int px(float d) {
        return Math.round(d * dp);
    }

    /** Hoogte die meegroeit met de lettergrootte (nooit kleiner dan bij normale tekst). */
    private int sp(float d) {
        return Math.round(d * Math.max(dp, getResources().getDisplayMetrics().scaledDensity));
    }

    private TextView text(float sp, int color, boolean bold) {
        TextView t = new TextView(getContext());
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        t.setTypeface(Typeface.create(bold ? "sans-serif-medium" : "sans-serif", Typeface.NORMAL));
        return t;
    }

    /** Tekst verkleint tot hij past, in plaats van afgekapt te worden: van max sp tot min dp. */
    private void autoSize(TextView t, int min, int max) {
        t.setEllipsize(null);
        // Geen setSingleLine: dan kijkt Android bij het verkleinen niet naar de breedte
        t.setSingleLine(false);
        t.setMaxLines(1);
        t.setAutoSizeTextTypeUniformWithConfiguration(px(min), Math.max(px(min) + 1, sp(max)), 1, TypedValue.COMPLEX_UNIT_PX);
    }

    private GradientDrawable rounded(int color, float radius) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(radius * dp);
        return g;
    }

    private TextView navButton(String s, String description, OnClickListener l) {
        TextView t = text(24, Theme.TEXT, true);
        t.setText(s);
        t.setGravity(Gravity.CENTER);
        t.setIncludeFontPadding(false);
        t.setBackground(rounded(Theme.BTN, 12));
        t.setContentDescription(description);
        t.setOnClickListener(l);
        return t;
    }

    private static void span(SpannableStringBuilder sb, String s, int color) {
        int start = sb.length();
        sb.append(s);
        sb.setSpan(new ForegroundColorSpan(color), start, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
    }

    private interface Swipe {
        void swipe(int dir);
    }

    /** ScrollView die een horizontale veeg doorgeeft (naar links = volgende). */
    private final class SwipeScroll extends ScrollView {
        private final Swipe swipe;
        private float downX, downY;
        private boolean horizontal;

        SwipeScroll(Context c, Swipe swipe) {
            super(c);
            this.swipe = swipe;
            setFillViewport(true);
        }

        @Override
        public boolean onInterceptTouchEvent(MotionEvent e) {
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    downX = e.getX();
                    downY = e.getY();
                    horizontal = false;
                    break;
                case MotionEvent.ACTION_MOVE: {
                    float dx = e.getX() - downX, dy = e.getY() - downY;
                    if (Math.abs(dx) > 30 * dp && Math.abs(dx) > Math.abs(dy) * 1.5f) horizontal = true;
                    if (horizontal) return true;
                    break;
                }
                default:
                    break;
            }
            return super.onInterceptTouchEvent(e);
        }

        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (horizontal) {
                if (e.getActionMasked() == MotionEvent.ACTION_UP) {
                    float dx = e.getX() - downX, dy = e.getY() - downY;
                    if (Math.abs(dx) > 60 * dp && Math.abs(dx) > Math.abs(dy) * 1.5f) swipe.swipe(dx < 0 ? 1 : -1);
                    horizontal = false;
                } else if (e.getActionMasked() == MotionEvent.ACTION_CANCEL) {
                    horizontal = false;
                }
                return true;
            }
            return super.onTouchEvent(e);
        }
    }

    /** Maandraster: per dag het nummer, maanfase of S/D, en een staafje voor het getijverschil. */
    private final class MonthGrid extends View {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path path = new Path();
        private final RectF rect = new RectF(), oval = new RectF();
        private final float gap, cellH, headH;
        private float downX, downY;

        MonthGrid(Context c) {
            super(c);
            gap = 6 * dp;
            cellH = 64 * dp;
            headH = 8 * dp + 14 * Math.max(dp, getResources().getDisplayMetrics().scaledDensity);
            setClickable(true);
            setFocusable(true);
        }

        /** De gekozen dag als zin, voor TalkBack: "14 december, getijverschil 85 cm, springtij". */
        private String zin() {
            java.text.SimpleDateFormat f = new java.text.SimpleDateFormat("d MMMM", L.locale());
            StringBuilder sb = new StringBuilder(f.format(new java.util.Date((selected + 12 * 3600) * 1000L)));
            Object st = states.get(key(year, month));
            GetijKalender.Day d = st instanceof GetijKalender.Month ? ((GetijKalender.Month) st).day(selected) : null;
            if (d != null && d.range != GetijKalender.NONE) sb.append(", ").append(L.t("getijverschil {0} cm", d.range));
            if (d != null && d.spring) sb.append(", ").append(L.t("springtij"));
            if (d != null && d.neap) sb.append(", ").append(L.t("doodtij"));
            return sb.toString();
        }

        /** De dag n verder of terug kiezen, binnen de getoonde maand. */
        private boolean stap(int n) {
            int aantal = GetijKalender.daysInMonth(year, month), i = -1;
            for (int k = 0; k < aantal; k++) if (GetijKalender.dayStart(year, month, k) == selected) i = k;
            int nieuw = i < 0 ? 0 : i + n;
            if (nieuw < 0 || nieuw >= aantal) return false;
            selected = GetijKalender.dayStart(year, month, nieuw);
            refresh();
            announceForAccessibility(zin());
            return true;
        }

        /** TalkBack: het raster is één element met de gekozen dag; vegen omhoog of omlaag kiest een andere dag. */
        @Override
        public void onInitializeAccessibilityNodeInfo(android.view.accessibility.AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(info);
            info.setContentDescription(L.t("Dagen van de maand") + ". " + zin());
            info.setScrollable(true);
            info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD);
            info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD);
        }

        @Override
        public boolean performAccessibilityAction(int action, android.os.Bundle args) {
            if (action == android.view.accessibility.AccessibilityNodeInfo.ACTION_SCROLL_FORWARD) return stap(1);
            if (action == android.view.accessibility.AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD) return stap(-1);
            return super.performAccessibilityAction(action, args);
        }

        @Override
        public boolean onKeyDown(int keyCode, android.view.KeyEvent event) {
            if (keyCode == android.view.KeyEvent.KEYCODE_DPAD_LEFT) return stap(-1);
            if (keyCode == android.view.KeyEvent.KEYCODE_DPAD_RIGHT) return stap(1);
            return super.onKeyDown(keyCode, event);
        }

        private int leadingBlanks() {
            Calendar c = Calendar.getInstance(L.locale());
            c.clear();
            c.set(year, month - 1, 1);
            return (c.get(Calendar.DAY_OF_WEEK) - c.getFirstDayOfWeek() + 7) % 7;
        }

        private int firstWeekday() {
            return Calendar.getInstance(L.locale()).getFirstDayOfWeek();
        }

        private int rows() {
            return (leadingBlanks() + GetijKalender.daysInMonth(year, month) + 6) / 7;
        }

        @Override
        protected void onMeasure(int w, int h) {
            int width = MeasureSpec.getSize(w);
            setMeasuredDimension(width, Math.round(headH + rows() * (cellH + gap)));
        }

        private float cellW() {
            return (getWidth() - 6 * gap) / 7f;
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float cw = cellW();
            // Weekdagen
            paint.setTextAlign(Paint.Align.CENTER);
            float letters = getResources().getDisplayMetrics().scaledDensity;
            paint.setTextSize(12 * letters);
            paint.setTypeface(Typeface.DEFAULT);
            paint.setColor(Theme.DIM);
            String[] names = Format.days();
            float breedste = 0;
            for (String s : names) breedste = Math.max(breedste, paint.measureText(s));
            if (breedste > cw) paint.setTextSize(12 * letters * cw / breedste);
            int fw = firstWeekday();
            for (int i = 0; i < 7; i++) {
                String s = names[(fw - 1 + i) % 7];
                canvas.drawText(s, i * (cw + gap) + cw / 2, headH - 8 * dp, paint);
            }
            Object st = states.get(key(year, month));
            GetijKalender.Month mo = st instanceof GetijKalender.Month ? (GetijKalender.Month) st : null;
            int lo = Integer.MAX_VALUE, hi = Integer.MIN_VALUE;
            if (mo != null) {
                for (GetijKalender.Day d : mo.days) {
                    if (d.range == GetijKalender.NONE) continue;
                    lo = Math.min(lo, d.range);
                    hi = Math.max(hi, d.range);
                }
            }
            boolean tidal = mo != null && mo.tidal();
            int blanks = leadingBlanks(), n = GetijKalender.daysInMonth(year, month);
            // Dagnummer en maantje (of S/D) moeten naast elkaar in een vakje passen
            paint.setTypeface(Typeface.create("sans-serif", Typeface.BOLD));
            paint.setTextSize(14 * letters);
            float nummer = paint.measureText("28");
            paint.setTextSize(11 * letters);
            float letter = Math.max(paint.measureText(L.t("S")), paint.measureText(L.t("D")));
            float vrij = cw - 8 * dp;
            float sd = letters * Math.min(1, Math.min((vrij - 12 * dp) / nummer, (vrij - 2 * dp) / (nummer + letter)));
            for (int i = 0; i < n; i++) {
                int pos = blanks + i;
                float x = (pos % 7) * (cw + gap), y = headH + (pos / 7) * (cellH + gap);
                long start = GetijKalender.dayStart(year, month, i);
                GetijKalender.Day d = mo != null ? mo.day(start) : null;
                boolean on = start == selected, isToday = start == today;
                rect.set(x, y, x + cw, y + cellH);
                paint.setStyle(Paint.Style.FILL);
                paint.setColor(on ? Theme.BTN : PANEL);
                canvas.drawRoundRect(rect, 10 * dp, 10 * dp, paint);
                if (on) {
                    paint.setStyle(Paint.Style.STROKE);
                    paint.setStrokeWidth(2 * dp);
                    paint.setColor(Theme.MEAS);
                    rect.inset(dp, dp);
                    canvas.drawRoundRect(rect, 9 * dp, 9 * dp, paint);
                    paint.setStyle(Paint.Style.FILL);
                }
                // Dagnummer
                paint.setTextAlign(Paint.Align.LEFT);
                paint.setTextSize(14 * sd);
                paint.setTypeface(Typeface.create("sans-serif", isToday ? Typeface.BOLD : Typeface.NORMAL));
                paint.setFakeBoldText(isToday);
                paint.setColor(isToday ? Theme.MEAS : Theme.TEXT);
                canvas.drawText(String.valueOf(i + 1), x + 4 * dp, y + 6 * dp + 14 * sd * 0.85f, paint);
                paint.setFakeBoldText(false);
                // Maanfase rechts, S/D ervoor (allebei als een dag springtij/doodtij en een maanfase heeft)
                float markRight = x + cw - 4 * dp, markTop = y + 6 * dp;
                if (d != null && !Double.isNaN(d.quarter)) {
                    float r = 5.5f * dp;
                    MoonView.draw(canvas, markRight - r, y + 6 * dp + r + dp, r, d.quarter, paint, path, oval);
                    // S/D links van het maantje, of eronder als het vakje te smal is
                    if (nummer * sd / letters + letter * sd / letters + 2 * r + 4 * dp <= vrij) markRight -= 2 * r + 2 * dp;
                    else markTop += 2 * r + 3 * dp;
                }
                if (d != null && (d.spring || d.neap)) {
                    paint.setTextAlign(Paint.Align.RIGHT);
                    paint.setTextSize(11 * sd);
                    paint.setFakeBoldText(true);
                    paint.setColor(d.spring ? Theme.WARN : Theme.DOWN);
                    canvas.drawText(d.spring ? L.t("S") : L.t("D"), markRight, markTop + 11 * sd * 0.9f, paint);
                    paint.setFakeBoldText(false);
                }
                // Staafje getijverschil
                if (tidal && d != null && d.range != GetijKalender.NONE) {
                    float bh = hi > lo ? 6 + (d.range - lo) / (float) (hi - lo) * 28 : 20;
                    int color = d.spring ? Theme.WARN : d.neap ? Theme.DOWN : on ? Theme.MEAS : Theme.ASTRO;
                    paint.setColor(color);
                    rect.set(x + cw / 2 - 4 * dp, y + cellH - 6 * dp - bh * dp, x + cw / 2 + 4 * dp, y + cellH - 6 * dp);
                    canvas.drawRoundRect(rect, 3 * dp, 3 * dp, paint);
                }
            }
        }

        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (e.getActionMasked() == MotionEvent.ACTION_DOWN) {
                downX = e.getX();
                downY = e.getY();
                return true;
            }
            if (e.getActionMasked() == MotionEvent.ACTION_UP) {
                if (Math.abs(e.getX() - downX) > 12 * dp || Math.abs(e.getY() - downY) > 12 * dp) return true;
                float cw = cellW();
                int colI = (int) (e.getX() / (cw + gap));
                int rowI = (int) ((e.getY() - headH) / (cellH + gap));
                if (e.getY() < headH || colI < 0 || colI > 6) return true;
                int i = rowI * 7 + colI - leadingBlanks();
                if (i >= 0 && i < GetijKalender.daysInMonth(year, month)) {
                    selected = GetijKalender.dayStart(year, month, i);
                    performClick();
                    refresh();
                }
                return true;
            }
            return true;
        }

        @Override
        public boolean performClick() {
            return super.performClick();
        }
    }

    /**
     * Getijlijn van één dag (astronomisch, gestippeld zoals in de grafiek), met de nacht donkerder
     * en hoog- en laagwater met hun tijd.
     */
    private final class DayChart extends View {
        private final GetijKalender.Day day;
        private final int[] curve;
        private final Astro.RiseSet sun;
        private final long now;
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);

        DayChart(Context c, GetijKalender.Day day, int[] curve, Astro.RiseSet sun, long now) {
            super(c);
            this.day = day;
            this.curve = curve;
            this.sun = sun;
            this.now = now;
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float sd = getResources().getDisplayMetrics().scaledDensity;
            float extra = Math.max(0, sd - dp);  // ruimte voor grotere letters
            float right = Math.max(6 * dp, 7 * sd), top = 18 * dp + 10 * extra, bottom = 22 * dp + 11 * extra;
            float span = Math.max(1, day.end - day.start);
            int vmin = Integer.MAX_VALUE, vmax = Integer.MIN_VALUE;
            for (GetijKalender.Extreme e : day.extremes) {
                vmin = Math.min(vmin, e.cm + shift);
                vmax = Math.max(vmax, e.cm + shift);
            }
            if (curve != null) {
                for (int v : curve) {
                    if (v == WaterData.NO_VALUE) continue;
                    vmin = Math.min(vmin, v + shift);
                    vmax = Math.max(vmax, v + shift);
                }
            }
            if (vmin > vmax) return;
            double pad = Math.max(5, (vmax - vmin) * 0.12);
            double lo = vmin - pad, hi = vmax + pad;
            paint.setTextSize(11 * sd);
            paint.setTypeface(Typeface.DEFAULT);
            float left = Math.max(34 * dp, 8 * dp + Math.max(paint.measureText(Format.signed((int) lo)),
                    paint.measureText(Format.signed((int) hi))));
            float w = getWidth() - left - right, h = getHeight() - top - bottom;

            // Nacht
            paint.setStyle(Paint.Style.FILL);
            paint.setColor((Theme.BG & 0x00FFFFFF) | 0xCC000000);
            if (sun.rise != 0) canvas.drawRect(left, top, x(sun.rise, left, w, span), top + h, paint);
            if (sun.set != 0) canvas.drawRect(x(sun.set, left, w, span), top, left + w, top + h, paint);

            // Hulplijnen op ronde waarden
            double range = hi - lo;
            double step = 1000;
            for (double s : new double[] {5, 10, 20, 25, 50, 100, 200, 250, 500}) {
                if (range / s <= 4) {
                    step = s;
                    break;
                }
            }
            paint.setTextSize(11 * sd);
            paint.setTypeface(Typeface.DEFAULT);
            paint.setStrokeWidth(Math.max(1, dp));
            for (double v = Math.ceil(lo / step) * step; v <= hi; v += step) {
                float yy = y(v, lo, hi, top, h);
                paint.setColor(v == 0 ? Theme.ZERO : Theme.GRID);
                canvas.drawLine(left, yy, left + w, yy, paint);
                paint.setColor(Theme.STN);
                paint.setTextAlign(Paint.Align.RIGHT);
                canvas.drawText(Format.signed((int) v), left - 6 * dp, yy + 4 * sd, paint);
            }
            paint.setTextAlign(Paint.Align.CENTER);
            java.util.Calendar klok = java.util.Calendar.getInstance();
            for (int hr = 0; hr <= 24; hr += 6) {
                // Op de klok, niet op een vaste afstand: bij het verzetten van de klok duurt een dag 23 of 25 uur
                klok.setTimeInMillis(day.start * 1000L);
                klok.set(java.util.Calendar.HOUR_OF_DAY, hr);
                float xx = left + w * (hr == 24 ? 1 : (klok.getTimeInMillis() / 1000L - day.start) / span);
                canvas.drawText(String.format(java.util.Locale.ROOT, "%02d", hr), xx, top + h + 5 * dp + 11 * sd, paint);
            }

            // Lijn
            if (curve != null) {
                Path p = new Path();
                boolean pen = false;
                for (int i = 0; i < curve.length; i++) {
                    if (curve[i] == WaterData.NO_VALUE) {
                        pen = false;
                        continue;
                    }
                    float px1 = x(day.start + (long) i * GetijKalender.SLOT, left, w, span), py = y(curve[i] + shift, lo, hi, top, h);
                    if (pen) p.lineTo(px1, py);
                    else p.moveTo(px1, py);
                    pen = true;
                }
                paint.setStyle(Paint.Style.STROKE);
                paint.setStrokeWidth(2.5f * dp);
                paint.setStrokeCap(Paint.Cap.ROUND);
                paint.setPathEffect(new DashPathEffect(new float[] {5 * dp, 5 * dp}, 0));
                paint.setColor(Theme.ASTRO);
                canvas.drawPath(p, paint);
                paint.setPathEffect(null);
                paint.setStyle(Paint.Style.FILL);
            }

            // Nu
            if (now >= day.start && now < day.end) {
                paint.setColor((Theme.TEXT & 0x00FFFFFF) | 0x80000000);
                paint.setStrokeWidth(Math.max(1, dp));
                float xn = x(now, left, w, span);
                canvas.drawLine(xn, top, xn, top + h, paint);
            }

            // Hoog- en laagwater
            paint.setTextSize(11 * sd);
            paint.setFakeBoldText(true);
            paint.setTextAlign(Paint.Align.CENTER);
            for (GetijKalender.Extreme e : day.extremes) {
                int c = e.high ? Theme.MEAS : Theme.LEG;
                float ex = x(e.t, left, w, span), ey = y(e.cm + shift, lo, hi, top, h);
                paint.setColor(c);
                canvas.drawCircle(ex, ey, 4 * dp, paint);
                float ly = e.high ? Math.max(top - 6 * dp, ey - 11 * dp) : Math.min(top + h + 4 * dp, ey + 12 * dp + 6 * extra);
                float lx = Math.min(Math.max(ex, left + 16 * sd), left + w - 16 * sd);
                canvas.drawText(Format.clock(e.t), lx, ly + 4 * sd, paint);
            }
            paint.setFakeBoldText(false);
        }

        private float x(long t, float left, float w, float span) {
            return left + (t - day.start) / span * w;
        }

        private float y(double v, double lo, double hi, float top, float h) {
            return top + h - (float) ((v - lo) / (hi - lo)) * h;
        }
    }
}
