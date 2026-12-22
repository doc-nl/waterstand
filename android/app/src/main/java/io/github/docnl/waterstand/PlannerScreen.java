package io.github.docnl.waterstand;

import android.app.AlertDialog;
import android.app.DatePickerDialog;
import android.app.TimePickerDialog;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Handler;
import android.os.Looper;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.style.ForegroundColorSpan;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import android.view.View;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.Calendar;
import java.util.List;
import java.util.TimeZone;
import java.util.concurrent.Executor;

/**
 * Stromingplanner (test): wanneer vertrekken van Dordrecht naar de Kilmonding (of terug), met
 * stroom, wind, donker en de Prins Hendrikbrug. Zelfde opzet als VaarplannerView.swift van de iOS-app.
 */
final class PlannerScreen extends FrameLayout {
    interface Host {
        void close();

        void style(AlertDialog d);
    }

    private final Host host;
    private final Executor executor;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final SharedPreferences prefs;
    private final float dp;

    private boolean toKil = true, arrive;
    private long target = System.currentTimeMillis() / 1000L + 4 * 3600;
    private Vaarplanner.Input data;
    private List<Vaarplanner.Trip> trips = new ArrayList<>();
    private long selected = -1;
    private boolean loading;
    private String error;

    private final LinearLayout col;
    private final TextView[] dirSeg = new TextView[2], modeSeg = new TextView[2];
    private final TextView routeText, targetBtn;
    private final LinearLayout answer, detail, legendRow;
    private final TextView chartTitle;
    private final ChartV chart;

    PlannerScreen(Context c, Host host, Executor executor) {
        super(c);
        this.host = host;
        this.executor = executor;
        prefs = c.getSharedPreferences("waterstand", Context.MODE_PRIVATE);
        dp = c.getResources().getDisplayMetrics().density;
        setBackgroundColor(Theme.BG);
        setClickable(true);

        LinearLayout outer = new LinearLayout(c);
        outer.setOrientation(LinearLayout.VERTICAL);
        addView(outer, new LayoutParams(-1, -1));

        // Kop: verversen, instellingen, titel, sluitkruisje rechtsboven
        LinearLayout bar = new LinearLayout(c);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(px(8), px(8), px(8), px(4));
        bar.addView(barButton("↻", L.t("Verversen"), new OnClickListener() {
            @Override
            public void onClick(View v) {
                fetch();
            }
        }));
        bar.addView(barButton("⚙", L.t("Instellingen stromingplanner"), new OnClickListener() {
            @Override
            public void onClick(View v) {
                openSettings();
            }
        }));
        TextView title = text(17, Theme.TEXT, true);
        title.setText(L.t("Stromingplanner (test)"));
        title.setGravity(Gravity.CENTER);
        bar.addView(title, new LinearLayout.LayoutParams(0, -2, 1f));
        bar.addView(Sluitknop.knop(c, new OnClickListener() {
            @Override
            public void onClick(View v) {
                PlannerScreen.this.host.close();
            }
        }), new LinearLayout.LayoutParams(px(Sluitknop.MAAT), px(Sluitknop.MAAT)));
        outer.addView(bar, new LinearLayout.LayoutParams(-1, -2));

        ScrollView sv = new ScrollView(c);
        outer.addView(sv, new LinearLayout.LayoutParams(-1, 0, 1f));
        col = new LinearLayout(c);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(px(16), px(8), px(16), px(16));
        sv.addView(col);

        segment(dirSeg, new String[] {L.t("Naar de Kil"), L.t("Naar Dordrecht")}, new Pick() {
            @Override
            public void pick(int k) {
                toKil = k == 0;
                recompute();
            }
        });
        routeText = text(14, Theme.DIM, false);
        routeText.setPadding(0, px(6), 0, px(12));
        col.addView(routeText);
        segment(modeSeg, new String[] {L.t("Vertrekken"), L.t("Aankomen om")}, new Pick() {
            @Override
            public void pick(int k) {
                arrive = k == 1;
                recompute();
            }
        });
        targetBtn = text(16, Theme.MEAS, false);
        targetBtn.setPadding(0, px(10), 0, 0);
        targetBtn.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                pickTarget();
            }
        });
        col.addView(targetBtn);

        answer = card();
        chartTitle = text(15, Theme.LEG, true);
        chartTitle.setText(L.t("Vaartijd per vertrektijd (knijp om te zoomen)"));
        chartTitle.setPadding(0, px(16), 0, px(6));
        col.addView(chartTitle);
        chart = new ChartV(c);
        col.addView(chart, new LinearLayout.LayoutParams(-1, px(190)));
        legendRow = new LinearLayout(c);
        legendRow.setPadding(0, px(8), 0, 0);
        for (int r = Vaarplanner.GOOD; r <= Vaarplanner.POOR; ++r) legendItem(lijntje(r), 24, Vaarplanner.woord(r));
        View nacht = new View(c);
        GradientDrawable nb = new GradientDrawable();
        nb.setCornerRadius(px(2));
        nb.setColor(0x1FFFFFFF);
        nacht.setBackground(nb);
        legendItem(nacht, 14, L.t("nacht"));
        col.addView(legendRow);
        detail = card();

        TextView src = text(12, Theme.DIM, false);
        src.setText(L.t("Bronnen: stroomverwachting Rijkswaterstaat (RWSOS), waterstand Rijkswaterstaat, wind Open-Meteo.") + " "
                + L.t("Goed (groen, doorgetrokken lijn): tot 20 minuten langer dan de snelste tocht in de komende 48 uur. Matig (oranje, gestreept): tot 45 minuten langer of wind tegen stroom. Afraden (rood, gestippeld): daarboven, bij 5 Bft of meer, of bij een dichte brug. Lengtes van de trajecten zijn schattingen. Alleen een hulpmiddel: kijk zelf goed uit."));
        src.setPadding(0, px(16), 0, 0);
        col.addView(src);

        recompute();
        fetch();
    }

    // ---- Bouwstenen ------------------------------------------------------------------------

    private int px(float d) {
        return Math.round(d * dp);
    }

    private TextView text(float sp, int color, boolean bold) {
        TextView t = new TextView(getContext());
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        t.setTypeface(Typeface.create(bold ? "sans-serif-medium" : "sans-serif", Typeface.NORMAL));
        return t;
    }

    private TextView barButton(String s, String naam, OnClickListener l) {
        TextView t = text(s.length() == 1 ? 22 : 16, Theme.MEAS, false);
        t.setText(s);
        t.setGravity(Gravity.CENTER);
        t.setPadding(px(12), px(6), px(12), px(6));
        t.setContentDescription(naam);
        t.setOnClickListener(l);
        return t;
    }

    private interface Pick {
        void pick(int k);
    }

    private void segment(final TextView[] seg, String[] names, final Pick pick) {
        LinearLayout row = new LinearLayout(getContext());
        for (int i = 0; i < names.length; ++i) {
            final int k = i;
            TextView t = text(15, Theme.STN, false);
            t.setText(names[i]);
            t.setGravity(Gravity.CENTER);
            t.setPadding(0, px(9), 0, px(9));
            t.setOnClickListener(new OnClickListener() {
                @Override
                public void onClick(View v) {
                    pick.pick(k);
                }
            });
            seg[i] = t;
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -2, 1f);
            lp.setMargins(px(2), 0, px(2), 0);
            row.addView(t, lp);
        }
        col.addView(row, new LinearLayout.LayoutParams(-1, -2));
    }

    private static void select(TextView[] seg, int sel, float dp) {
        for (int i = 0; i < seg.length; ++i) {
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(10 * dp);
            bg.setColor(i == sel ? Theme.DONE : Theme.BTN);
            Theme.rand(bg, i == sel, dp);
            seg[i].setSelected(i == sel);
            seg[i].setBackground(bg);
            seg[i].setTextColor(i == sel ? Theme.TEXT : Theme.STN);
        }
    }

    private LinearLayout card() {
        LinearLayout l = new LinearLayout(getContext());
        l.setOrientation(LinearLayout.VERTICAL);
        l.setPadding(px(14), px(14), px(14), px(14));
        GradientDrawable bg = new GradientDrawable();
        bg.setCornerRadius(px(14));
        bg.setColor(0xFF0C1C28);
        l.setBackground(bg);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.topMargin = px(14);
        col.addView(l, lp);
        return l;
    }

    /** Stukje lijn voor de legenda, in het patroon van de beoordeling. */
    private View lijntje(final int rating) {
        return new View(getContext()) {
            private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

            @Override
            protected void onDraw(Canvas c) {
                patroon(p, rating);
                Path l = new Path();
                l.moveTo(2 * dp, getHeight() / 2f);
                l.lineTo(getWidth() - 2 * dp, getHeight() / 2f);
                c.drawPath(l, p);
            }
        };
    }

    /** Kleur en patroon van een beoordeling: doorgetrokken, gestreept of gestippeld. */
    private void patroon(Paint p, int rating) {
        p.setStyle(Paint.Style.STROKE);
        p.setColor(Vaarplanner.color(rating));
        boolean stip = rating == Vaarplanner.POOR;
        p.setStrokeWidth((stip ? 3.5f : 3f) * dp);
        p.setStrokeCap(stip ? Paint.Cap.ROUND : Paint.Cap.BUTT);
        p.setPathEffect(rating == Vaarplanner.GOOD ? null
                : new DashPathEffect(stip ? new float[] {0.1f * dp, 6 * dp} : new float[] {7 * dp, 3 * dp}, 0));
    }

    private void legendItem(View sw, int breed, String s) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(px(breed), px(8));
        lp.gravity = Gravity.CENTER_VERTICAL;
        lp.rightMargin = px(5);
        legendRow.addView(sw, lp);
        TextView t = text(13, Theme.DIM, false);
        t.setText(s);
        t.setPadding(0, 0, px(14), 0);
        legendRow.addView(t);
    }

    private TextView add(LinearLayout box, CharSequence s, float sp, int color, boolean bold) {
        TextView t = text(sp, color, bold);
        t.setText(s);
        t.setPadding(0, px(2), 0, px(2));
        box.addView(t);
        return t;
    }

    // ---- Instellingen ---------------------------------------------------------------------

    private double speedKmh() {
        return prefs.getFloat("vp_speed", 10f);
    }

    private double boatHeight() {
        return prefs.getFloat("vp_height", 1.5f);
    }

    private double refLevel() {
        return prefs.getFloat("vp_ref", 1.97f);
    }

    private boolean knots() {
        return prefs.getBoolean("vp_knots", false);
    }

    private Vaarplanner.Settings settings() {
        Vaarplanner.Settings s = new Vaarplanner.Settings();
        s.speedKmh = speedKmh();
        s.boatHeight = boatHeight();
        s.refLevel = refLevel();
        return s;
    }

    private void openSettings() {
        final Context c = getContext();
        LinearLayout box = new LinearLayout(c);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setPadding(px(20), px(8), px(20), px(8));
        final TextView[] unit = new TextView[2];
        LinearLayout row = new LinearLayout(c);
        for (int i = 0; i < 2; ++i) {
            TextView t = text(15, Theme.STN, false);
            t.setText(i == 0 ? L.t("km/u") : L.t("knopen"));
            t.setGravity(Gravity.CENTER);
            t.setPadding(0, px(9), 0, px(9));
            unit[i] = t;
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -2, 1f);
            lp.setMargins(px(2), 0, px(2), 0);
            row.addView(t, lp);
        }
        box.addView(row);
        final TextView speed = stepRow(box);
        add(box, L.t("Een sleep lelievletten vaart ongeveer 10 km/u (5,4 kn, rompsnelheid). De eenheid geldt ook voor de stroom."),
                13, Theme.DIM, false);
        TextView br = add(box, "Prins Hendrikbrug", 16, Theme.TEXT, true);
        br.setPadding(0, px(18), 0, px(4));
        final TextView height = stepRow(box);
        final TextView ref = stepRow(box);
        add(box, L.t("Doorvaarthoogte dicht 4,2 m bij het referentiepeil (volgens Waterkaart NAP +1,97 m, nog te bevestigen). De planner rekent met de verwachte waterstand in Dordrecht. Bediening op afroep om xx:10 en xx:40, 08:00–12:00, 12:30–18:00 en 18:30–21:30."), 13, Theme.DIM, false);
        TextView w = add(box, L.t("Waarschuwing bij wind vanaf 4 Bft tegen de stroom in, of vanaf 5 Bft uit elke richting."),
                13, Theme.DIM, false);
        w.setPadding(0, px(14), 0, 0);

        final Runnable refresh = new Runnable() {
            @Override
            public void run() {
                select(unit, knots() ? 1 : 0, dp);
                double sp = knots() ? Math.round(speedKmh() / Vaarplanner.KMH_PER_KNOT * 10) / 10.0 : speedKmh();
                speed.setText(L.t("Snelheid door het water: {0} {1}", Vaarplanner.dec(sp), knots() ? "kn" : L.t("km/u")));
                height.setText(L.t("Hoogte boven water: {0} m", Vaarplanner.dec(boatHeight())));
                ref.setText(L.t("Referentiepeil brug: NAP {0} m", Vaarplanner.dec(refLevel())));
                recompute();
            }
        };
        for (int i = 0; i < 2; ++i) {
            final boolean k = i == 1;
            unit[i].setOnClickListener(new OnClickListener() {
                @Override
                public void onClick(View v) {
                    prefs.edit().putBoolean("vp_knots", k).apply();
                    refresh.run();
                }
            });
        }
        bindStep(speed, new Step() {
            @Override
            public void step(int dir) {
                double v;
                if (knots()) {
                    double kn = Math.round(speedKmh() / Vaarplanner.KMH_PER_KNOT * 10) / 10.0 + dir * 0.1;
                    v = Math.max(1.5, Math.min(13.5, kn)) * Vaarplanner.KMH_PER_KNOT;
                } else {
                    v = Math.max(3, Math.min(25, speedKmh() + dir * 0.5));
                }
                prefs.edit().putFloat("vp_speed", (float) v).apply();
            }
        }, refresh);
        bindStep(height, new Step() {
            @Override
            public void step(int dir) {
                prefs.edit().putFloat("vp_height", (float) (Math.round(Math.max(0.5, Math.min(20, boatHeight() + dir * 0.1)) * 10) / 10.0)).apply();
            }
        }, refresh);
        bindStep(ref, new Step() {
            @Override
            public void step(int dir) {
                prefs.edit().putFloat("vp_ref", (float) (Math.round(Math.max(-1, Math.min(3, refLevel() + dir * 0.01)) * 100) / 100.0)).apply();
            }
        }, refresh);
        refresh.run();
        ScrollView sv = new ScrollView(c);
        sv.addView(box);
        host.style(Sluitknop.dialoog(new AlertDialog.Builder(c, android.R.style.Theme_Material_Dialog_Alert)
                .setView(sv), c, L.t("Instellingen planner")));
    }

    private interface Step {
        void step(int dir);
    }

    /** Regel met tekst en knoppen − en +; geeft de tekst. */
    private TextView stepRow(LinearLayout box) {
        LinearLayout row = new LinearLayout(getContext());
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, px(10), 0, px(4));
        TextView t = text(15, Theme.TEXT, false);
        row.addView(t, new LinearLayout.LayoutParams(0, -2, 1f));
        for (String s : new String[] {"−", "+"}) {
            Button b = new Button(getContext());
            b.setText(s);
            b.setTextSize(TypedValue.COMPLEX_UNIT_SP, 20);
            b.setTextColor(Theme.TEXT);
            GradientDrawable bg = new GradientDrawable();
            bg.setShape(GradientDrawable.OVAL);
            bg.setColor(Theme.BTN);
            b.setBackground(bg);
            b.setPadding(0, 0, 0, 0);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(px(40), px(40));
            lp.leftMargin = px(8);
            row.addView(b, lp);
        }
        box.addView(row);
        return t;
    }

    private void bindStep(TextView t, final Step step, final Runnable refresh) {
        LinearLayout row = (LinearLayout) t.getParent();
        for (int k = 1; k <= 2; ++k) {
            final int dir = k == 1 ? -1 : 1;
            row.getChildAt(k).setOnClickListener(new OnClickListener() {
                @Override
                public void onClick(View v) {
                    step.step(dir);
                    refresh.run();
                }
            });
        }
    }

    private void pickTarget() {
        final Calendar cal = Calendar.getInstance();
        cal.setTimeInMillis(target * 1000L);
        DatePickerDialog dp1 = new DatePickerDialog(getContext(), android.R.style.Theme_Material_Dialog_Alert,
                new DatePickerDialog.OnDateSetListener() {
                    @Override
                    public void onDateSet(android.widget.DatePicker v, int y, int m, int d) {
                        cal.set(y, m, d);
                        new TimePickerDialog(getContext(), android.R.style.Theme_Material_Dialog_Alert,
                                new TimePickerDialog.OnTimeSetListener() {
                                    @Override
                                    public void onTimeSet(android.widget.TimePicker v2, int h, int mi) {
                                        cal.set(Calendar.HOUR_OF_DAY, h);
                                        cal.set(Calendar.MINUTE, mi);
                                        cal.set(Calendar.SECOND, 0);
                                        target = cal.getTimeInMillis() / 1000L;
                                        recompute();
                                    }
                                }, cal.get(Calendar.HOUR_OF_DAY), cal.get(Calendar.MINUTE), true).show();
                    }
                }, cal.get(Calendar.YEAR), cal.get(Calendar.MONTH), cal.get(Calendar.DAY_OF_MONTH));
        long now = System.currentTimeMillis();
        dp1.getDatePicker().setMinDate(now - 60000);
        dp1.getDatePicker().setMaxDate(now + 5 * 86400000L);
        dp1.show();
    }

    // ---- Gegevens en antwoord --------------------------------------------------------------

    private void fetch() {
        if (loading) return;
        loading = true;
        error = null;
        recompute();
        final long now = System.currentTimeMillis() / 1000L;
        executor.execute(new Runnable() {
            @Override
            public void run() {
                Vaarplanner.Input d = null;
                String err = null;
                try {
                    d = Vaarplanner.fetch(now);
                } catch (java.net.UnknownHostException e) {
                    err = L.t("geen internetverbinding");
                } catch (Exception e) {
                    err = e.getMessage() != null ? e.getMessage() : L.t("geen verbinding");
                }
                final Vaarplanner.Input r = d;
                final String e2 = err;
                handler.post(new Runnable() {
                    @Override
                    public void run() {
                        loading = false;
                        if (r != null) data = r;
                        error = e2;
                        recompute();
                    }
                });
            }
        });
    }

    private long nowS() {
        return System.currentTimeMillis() / 1000L;
    }

    private Vaarplanner.Trip answerTrip() {
        long now = nowS();
        return arrive ? Vaarplanner.latestDeparture(trips, target) : Vaarplanner.best(trips, now, now + 86400, false);
    }

    private Vaarplanner.Trip daylightAlternative(Vaarplanner.Trip a) {
        if (arrive || a == null || !a.dark) return null;
        long now = nowS();
        return Vaarplanner.best(trips, now, now + 86400, true);
    }

    /** "Even snel tussen 08:40 en 09:30" als het dal breder is dan één vertrektijd. */
    private String window(Vaarplanner.Trip t, boolean daylightOnly) {
        List<Vaarplanner.Trip> pool = new ArrayList<>();
        for (Vaarplanner.Trip x : trips) if (!daylightOnly || !x.dark) pool.add(x);
        List<Vaarplanner.Trip> run = Vaarplanner.plateau(pool, t, 1);
        Vaarplanner.Trip first = run.get(0), last = run.get(run.size() - 1);
        if (last.depart <= first.depart) return null;
        String s = L.t("Even snel tussen {0} en {1}", Format.clock(first.depart), Format.clock(last.depart));
        if (daylightOnly && Vaarplanner.justAfterSunrise(first.depart)) s += " " + L.t("(vanaf zonsopkomst)");
        return s;
    }

    private Vaarplanner.Trip selectedTrip() {
        for (Vaarplanner.Trip t : trips) if (t.depart == selected) return t;
        return null;
    }

    private void recompute() {
        select(dirSeg, toKil ? 0 : 1, dp);
        select(modeSeg, arrive ? 1 : 0, dp);
        routeText.setText(toKil ? L.t("Prins Clausbrug (Wantij) → Kilmonding bij Bruggehof")
                : L.t("Kilmonding bij Bruggehof → Prins Clausbrug (Wantij)"));
        targetBtn.setVisibility(arrive ? VISIBLE : GONE);
        targetBtn.setText(L.t("Aankomen om") + " " + Vaarplanner.dayClock(target) + "  " + L.t("(tik om te wijzigen)"));
        trips = data != null ? Vaarplanner.trips(data, settings(), toKil, nowS()) : new ArrayList<Vaarplanner.Trip>();
        Vaarplanner.Trip a = answerTrip();
        selected = a != null ? a.depart : trips.isEmpty() ? -1 : trips.get(0).depart;
        renderAnswer(a);
        boolean any = !trips.isEmpty();
        chartTitle.setVisibility(any ? VISIBLE : GONE);
        chart.setVisibility(any ? VISIBLE : GONE);
        legendRow.setVisibility(any ? VISIBLE : GONE);
        chart.resetZoom();
        renderDetail();
    }

    private void renderAnswer(Vaarplanner.Trip a) {
        answer.removeAllViews();
        if (loading && data == null) {
            add(answer, L.t("Verwachting ophalen…"), 16, Theme.LEG, false);
            return;
        }
        if (error != null && data == null) {
            add(answer, L.t("Ophalen mislukt: {0}", error), 16, Theme.ERR, false);
            return;
        }
        if (data == null) return;
        if (a == null) {
            add(answer, arrive ? L.t("Geen tocht gevonden die op tijd aankomt binnen de verwachting.")
                    : L.t("Geen verwachting beschikbaar."), 16, Theme.WARN, false);
        } else {
            add(answer, arrive ? L.t("Uiterlijk vertrekken") : L.t("Beste vertrek (komende 24 uur)"), 14, Theme.DIM, false);
            add(answer, L.t("{0} → aankomst {1}", Vaarplanner.dayClock(a.depart), Format.clock(a.arrive)), 22,
                    Vaarplanner.color(a.rating), true);
            add(answer, L.t("vaartijd {0}", Vaarplanner.duration(a.minutes())) + " " + Format.DOT + " " + Vaarplanner.woord(a.rating), 15, Theme.LEG, false);
            String r = arrive ? null : window(a, false);
            if (r != null) add(answer, r, 13, Theme.DIM, false);
            for (String w : a.warnings) add(answer, "⚠ " + w, 14, Theme.WARN, false);
            final Vaarplanner.Trip d = daylightAlternative(a);
            if (d != null) {
                TextView t = add(answer, L.t("Bij daglicht: {0} → {1} ({2})", Vaarplanner.dayClock(d.depart), Format.clock(d.arrive),
                        Vaarplanner.duration(d.minutes())) + " " + Format.DOT + " " + Vaarplanner.woord(d.rating), 16, Vaarplanner.color(d.rating), true);
                t.setPadding(0, px(6), 0, 0);
                t.setOnClickListener(new OnClickListener() {
                    @Override
                    public void onClick(View v) {
                        selected = d.depart;
                        chart.invalidate();
                        renderDetail();
                    }
                });
                String rd = window(d, true);
                if (rd != null) add(answer, rd, 13, Theme.DIM, false);
            }
        }
        for (String n : data.notes) add(answer, n, 13, Theme.DIM, false);
        if (error != null) add(answer, L.t("Verversen mislukt: {0}", error), 13, Theme.ERR, false);
    }

    private void renderDetail() {
        detail.removeAllViews();
        Vaarplanner.Trip trip = selectedTrip();
        detail.setVisibility(trip != null ? VISIBLE : GONE);
        if (trip == null) return;
        add(detail, L.t("Vertrek {0}, aankomst {1} ({2})", Vaarplanner.dayClock(trip.depart), Format.clock(trip.arrive),
                Vaarplanner.duration(trip.minutes())) + " " + Format.DOT + " " + Vaarplanner.woord(trip.rating), 15, Theme.TEXT, true);
        for (Vaarplanner.Leg leg : trip.legs) {
            LinearLayout row = new LinearLayout(getContext());
            row.setPadding(0, px(8), 0, px(8));
            LinearLayout l = new LinearLayout(getContext());
            l.setOrientation(LinearLayout.VERTICAL);
            add(l, leg.segment.name, 15, Theme.TEXT, false);
            add(l, Format.clock(leg.start) + "–" + Format.clock(leg.end), 13, Theme.DIM, false);
            row.addView(l, new LinearLayout.LayoutParams(0, -2, 1f));
            LinearLayout r = new LinearLayout(getContext());
            r.setOrientation(LinearLayout.VERTICAL);
            r.setGravity(Gravity.END);
            TextView cur = add(r, Vaarplanner.current(leg.along, knots()), 15,
                    Double.isNaN(leg.along) ? Theme.DIM : leg.along >= 0 ? Theme.UP : Theme.ERR, false);
            cur.setGravity(Gravity.END);
            if (leg.windBft >= 0 && !Double.isNaN(leg.windFrom)) {
                TextView w = add(r, L.t("wind {0} Bft {1}", leg.windBft, Vaarplanner.compass(leg.windFrom))
                        + (leg.windAgainst ? L.t(", tegen stroom") : ""), 13, leg.windAgainst ? Theme.WARN : Theme.DIM, false);
                w.setGravity(Gravity.END);
            }
            row.addView(r, new LinearLayout.LayoutParams(-2, -2));
            detail.addView(row);
            View div = new View(getContext());
            div.setBackgroundColor(Theme.GRID);
            detail.addView(div, new LinearLayout.LayoutParams(-1, Math.max(1, px(1))));
        }
        String s = L.t("Prins Hendrikbrug om {0}:", Format.clock(trip.bridgeTime)) + " "
                + (trip.bridgeOpen ? L.t("draait op afroep") : L.t("draait niet"));
        if (!Double.isNaN(trip.bridgeClearance))
            s += L.t(", doorvaarthoogte dicht (indicatief) ca. {0} m", Vaarplanner.dec1(trip.bridgeClearance));
        TextView b = add(detail, s, 13, Theme.DIM, false);
        b.setPadding(0, px(8), 0, 0);
        String w = data != null ? Vaarplanner.wantijAt(data, toKil ? trip.depart : trip.arrive) : null;
        if (w != null) add(detail, w, 13, Theme.DIM, false);
    }

    // ---- Grafiek: vertrektijd tegen vaartijd ------------------------------------------------

    /**
     * Vertrektijd (horizontaal) tegen vaartijd (verticaal), gekleurd naar beoordeling, met de
     * nacht grijs. Tik of sleep om een vertrektijd te kiezen; knijp om te zoomen (6 tot 48 uur).
     */
    private final class ChartV extends View {
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        private double spanH = Vaarplanner.HORIZON_HOURS;
        private long startOffset;
        private final ScaleGestureDetector scale;
        private boolean scaling;

        ChartV(Context c) {
            super(c);
            setFocusable(true);
            setContentDescription(L.t("Vaartijd per vertrektijd"));
            scale = new ScaleGestureDetector(c, new ScaleGestureDetector.SimpleOnScaleGestureListener() {
                @Override
                public boolean onScale(ScaleGestureDetector d) {
                    zoom(d.getScaleFactor());
                    return true;
                }
            });
        }

        /** De gekozen tocht als zin, voor TalkBack. */
        private String zin() {
            Vaarplanner.Trip t = selectedTrip();
            if (t == null) return "";
            return L.t("Vertrek {0}, aankomst {1} ({2})", Vaarplanner.dayClock(t.depart), Format.clock(t.arrive),
                    Vaarplanner.duration(t.minutes())) + ", " + Vaarplanner.woord(t.rating);
        }

        /** Een aantal vertrektijden (van 10 minuten) verder of terug; het venster schuift mee. */
        private boolean stap(int n) {
            if (trips.isEmpty()) return false;
            int i = Math.max(0, trips.indexOf(selectedTrip()));
            selected = trips.get(Math.max(0, Math.min(trips.size() - 1, i + n))).depart;
            window();
            long first = trips.get(0).depart;
            if (selected < t0) startOffset = selected - first;
            else if (selected > t1) startOffset = selected - (t1 - t0) - first;
            renderDetail();
            invalidate();
            announceForAccessibility(zin());
            return true;
        }

        @Override
        public void onInitializeAccessibilityNodeInfo(android.view.accessibility.AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(info);
            info.setContentDescription(L.t("Vaartijd per vertrektijd") + ". " + zin());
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

        void resetZoom() {
            spanH = Vaarplanner.HORIZON_HOURS;
            startOffset = 0;
            invalidate();
        }

        private final float left = 34 * dp, bottomH = 22 * dp, topY = 6 * dp;
        private long t0, t1;

        private void window() {
            long first = trips.get(0).depart, lastT = Math.max(trips.get(trips.size() - 1).depart, first + 600);
            long full = lastT - first;
            long span = Math.min(full, (long) (spanH * 3600));
            t0 = first + Math.max(0, Math.min(startOffset, full - span));
            t1 = t0 + Math.max(600, span);
        }

        private void zoom(float factor) {
            if (trips.isEmpty()) return;
            window();
            long first = trips.get(0).depart, full = Math.max(600, trips.get(trips.size() - 1).depart - first);
            double maxH = full / 3600.0, span = (t1 - t0) / 3600.0;
            double newH = Math.max(Math.min(6, maxH), Math.min(maxH, span / factor));
            long focus = selected >= 0 ? selected : t0 + (t1 - t0) / 2;
            double k = newH * 3600 / Math.max(1, t1 - t0);
            long newStart = focus - (long) ((focus - t0) * k);
            spanH = newH;
            startOffset = Math.max(0, Math.min(full - (long) (newH * 3600), newStart - first));
            invalidate();
        }

        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (trips.isEmpty()) return false;
            getParent().requestDisallowInterceptTouchEvent(true);
            scale.onTouchEvent(e);
            if (e.getPointerCount() > 1) scaling = true;
            if (e.getActionMasked() == MotionEvent.ACTION_DOWN) scaling = false;
            if (!scaling && (e.getActionMasked() == MotionEvent.ACTION_DOWN || e.getActionMasked() == MotionEvent.ACTION_MOVE)) {
                window();
                float pw = getWidth() - left - 4 * dp;
                long first = trips.get(0).depart, full = trips.get(trips.size() - 1).depart - first;
                long span = t1 - t0;
                // tegen de rand slepen schuift een ingezoomd venster mee
                if (span < full) {
                    long step = Math.max(600, span / 40);
                    if (e.getX() < left + 16 * dp) startOffset = Math.max(0, (t0 - first) - step);
                    if (e.getX() > left + pw - 16 * dp) startOffset = Math.min(full - span, (t0 - first) + step);
                }
                double f = Math.max(0, Math.min(pw, e.getX() - left)) / pw;
                long t = t0 + (long) (f * (t1 - t0));
                Vaarplanner.Trip best = null;
                for (Vaarplanner.Trip tr : trips)
                    if (best == null || Math.abs(tr.depart - t) < Math.abs(best.depart - t)) best = tr;
                if (best != null && best.depart != selected) {
                    selected = best.depart;
                    renderDetail();
                }
                invalidate();
            }
            if (e.getActionMasked() == MotionEvent.ACTION_UP || e.getActionMasked() == MotionEvent.ACTION_CANCEL) {
                getParent().requestDisallowInterceptTouchEvent(false);
            }
            return true;
        }

        private float x(long t, float pw) {
            return left + (float) ((double) (t - t0) / (t1 - t0)) * pw;
        }

        private float y(int m, double lo, double hi, float ph) {
            return topY + ph - (float) ((m - lo) / Math.max(1, hi - lo)) * ph;
        }

        @Override
        protected void onDraw(Canvas c) {
            if (trips.isEmpty()) return;
            window();
            float w = getWidth(), h = getHeight();
            float pw = w - left - 4 * dp, ph = h - bottomH - topY;
            List<Vaarplanner.Trip> vis = new ArrayList<>();
            for (Vaarplanner.Trip t : trips) if (t.depart >= t0 - 600 && t.depart <= t1 + 600) vis.add(t);
            if (vis.isEmpty()) vis = trips;
            int mn = Integer.MAX_VALUE, mx = 0;
            for (Vaarplanner.Trip t : vis) {
                mn = Math.min(mn, t.minutes());
                mx = Math.max(mx, t.minutes());
            }
            double lo = Math.max(0, (mn - 10) / 10 * 10), hi = (mx + 19) / 10 * 10;
            TimeZone tz = TimeZone.getDefault();
            c.save();
            c.clipRect(left, 0, left + pw, h);
            // nacht
            p.setStyle(Paint.Style.FILL);
            p.setColor(0x12FFFFFF);
            for (long day = t0 - 86400; day < t1 + 86400; day += 86400) {
                Astro.RiseSet sun = Astro.sun(day, Vaarplanner.LAT, Vaarplanner.LON, tz);
                if (sun.rise > 0 && sun.set > 0) {
                    Astro.RiseSet next = Astro.sun(day + 86400, Vaarplanner.LAT, Vaarplanner.LON, tz);
                    long a = Math.max(t0, sun.set), b = Math.min(t1, next.rise > 0 ? next.rise : sun.set + 15 * 3600);
                    if (b > a) c.drawRect(x(a, pw), topY, x(b, pw), topY + ph, p);
                }
            }
            // rasterlijnen per 30 minuten vaartijd
            p.setColor(Theme.GRID);
            p.setStrokeWidth(Math.max(1, dp));
            for (int m = (int) lo; m <= hi; m += 10) if (m % 30 == 0) c.drawLine(left, y(m, lo, hi, ph), left + pw, y(m, lo, hi, ph), p);
            // lijn
            // Stukken met dezelfde beoordeling als één lijn, anders komt het patroon niet uit
            Path stuk = new Path();
            int soort = -1;
            for (int i = 1; i <= vis.size(); ++i) {
                Vaarplanner.Trip a = vis.get(i - 1), b = i < vis.size() ? vis.get(i) : null;
                int r = b == null || b.depart - a.depart > 600 ? -1 : Math.max(a.rating, b.rating);
                if (r != soort) {
                    if (soort >= 0) {
                        patroon(p, soort);
                        c.drawPath(stuk, p);
                    }
                    stuk.reset();
                    if (r >= 0) stuk.moveTo(x(a.depart, pw), y(a.minutes(), lo, hi, ph));
                    soort = r;
                }
                if (r >= 0) stuk.lineTo(x(b.depart, pw), y(b.minutes(), lo, hi, ph));
            }
            p.setPathEffect(null);
            p.setStyle(Paint.Style.FILL);
            // gekozen vertrek
            Vaarplanner.Trip sel = selectedTrip();
            if (sel != null && sel.depart >= t0 && sel.depart <= t1) {
                p.setColor(0x99EAF2F6);
                p.setStrokeWidth(Math.max(1, dp));
                float sx = x(sel.depart, pw);
                c.drawLine(sx, topY, sx, topY + ph, p);
                p.setColor(Theme.TEXT);
                c.drawCircle(sx, y(sel.minutes(), lo, hi, ph), 5 * dp, p);
            }
            c.restore();
            // labels
            p.setColor(Theme.DIM);
            p.setTextSize(10 * getResources().getDisplayMetrics().scaledDensity);
            p.setTextAlign(Paint.Align.CENTER);
            Paint.FontMetrics fm = p.getFontMetrics();
            for (int m = (int) lo; m <= hi; m += 10) {
                if (m % 30 != 0) continue;
                c.drawText(Vaarplanner.shortDuration(m), 16 * dp, y(m, lo, hi, ph) - (fm.ascent + fm.descent) / 2, p);
            }
            long span = t1 - t0;
            int step = span > 30 * 3600 ? 12 : span > 14 * 3600 ? 6 : span > 7 * 3600 ? 3 : 1;
            Calendar cal = Calendar.getInstance();
            cal.setTimeInMillis(t0 * 1000L);
            cal.set(Calendar.HOUR_OF_DAY, 0);
            cal.set(Calendar.MINUTE, 0);
            cal.set(Calendar.SECOND, 0);
            cal.set(Calendar.MILLISECOND, 0);
            while (cal.getTimeInMillis() / 1000L <= t1) {
                long d0 = cal.getTimeInMillis() / 1000L;
                for (int hh = 0; hh < 24; hh += step) {
                    long t = d0 + hh * 3600L;
                    if (t < t0 || t > t1) continue;
                    String clock = Format.clock(t);
                    String lbl = clock.equals("00:00") ? Format.days()[cal.get(Calendar.DAY_OF_WEEK) - 1]
                            : step >= 6 ? clock.substring(0, 2) : clock;
                    c.drawText(lbl, x(t, pw), h - 8 * dp - (fm.ascent + fm.descent) / 2, p);
                }
                cal.add(Calendar.DAY_OF_MONTH, 1);
            }
        }
    }

    static CharSequence colored(String a, int ca, String b, int cb) {
        SpannableStringBuilder sb = new SpannableStringBuilder(a);
        sb.setSpan(new ForegroundColorSpan(ca), 0, a.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        int s = sb.length();
        sb.append(b);
        sb.setSpan(new ForegroundColorSpan(cb), s, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        return sb;
    }
}
