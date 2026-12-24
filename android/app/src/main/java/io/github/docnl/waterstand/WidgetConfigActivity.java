package io.github.docnl.waterstand;

import android.app.Activity;
import android.appwidget.AppWidgetManager;
import android.content.Intent;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.Editable;
import android.text.TextWatcher;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.TextView;

import java.text.Collator;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;

/**
 * Instellingen van een widget bij het plaatsen (en bij opnieuw instellen): het meetpunt,
 * automatisch of vast, en bij de grafiekwidgets hoe ver de grafiek terug en vooruit kijkt.
 */
public class WidgetConfigActivity extends Activity {
    private static final int[] TERUG = {3, 6, 12, 24}, VOORUIT = {6, 12, 24, 48};

    private int id = AppWidgetManager.INVALID_APPWIDGET_ID;
    private int terug, vooruit;
    private final List<Stations.Station> all = new ArrayList<>();
    private final List<Stations.Station> shown = new ArrayList<>();
    private ArrayAdapter<String> adapter;

    @Override
    protected void attachBaseContext(android.content.Context base) {
        super.attachBaseContext(base);
        Taal.zetVenstertaal(this, base);
    }

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        setResult(RESULT_CANCELED);
        Bundle ex = getIntent().getExtras();
        if (ex != null) id = ex.getInt(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID);
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish();
            return;
        }
        WaterWidget.init(this);
        terug = WaterWidget.terug(this, id);
        vooruit = WaterWidget.vooruit(this, id);
        int kind = WaterWidget.kindOf(this, id);
        float dp = getResources().getDisplayMetrics().density;
        getWindow().setStatusBarColor(Theme.BG);
        getWindow().setNavigationBarColor(Theme.BG);

        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding((int) (16 * dp), (int) (16 * dp), (int) (16 * dp), 0);

        TextView title = new TextView(this);
        title.setText(kind == WaterWidget.BREED ? L.t("Widget: waterstand en grafiek")
                : kind == WaterWidget.GRAFIEK ? L.t("Widget: grafiek") : L.t("Widget: waterstand"));
        title.setTextColor(Theme.TEXT);
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 20);
        title.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        col.addView(title);

        if (kind != WaterWidget.GETAL) {
            col.addView(label(L.t("Grafiek: uren terug"), dp));
            col.addView(keuze(TERUG, terug, true, dp), new LinearLayout.LayoutParams(-1, -2));
            col.addView(label(L.t("Grafiek: uren vooruit"), dp));
            col.addView(keuze(VOORUIT, vooruit, false, dp), new LinearLayout.LayoutParams(-1, -2));
        }

        col.addView(label(L.t("Meetpunt"), dp));
        EditText search = new EditText(this);
        search.setHint(L.t("Zoeken"));
        search.setSingleLine(true);
        search.setTextColor(Theme.TEXT);
        search.setHintTextColor(Theme.DIM);
        col.addView(search, new LinearLayout.LayoutParams(-1, -2));

        // Automatisch bovenaan, daarna de meetpunten met verwachting of astronomisch getij op naam
        for (Stations.Station s : Stations.ALL) if (s.full()) all.add(s);
        final Collator col8 = Collator.getInstance(L.locale());
        Collections.sort(all, new Comparator<Stations.Station>() {
            @Override
            public int compare(Stations.Station a, Stations.Station b) {
                return col8.compare(a.naam, b.naam);
            }
        });
        ListView list = new ListView(this);
        adapter = new ArrayAdapter<String>(this, android.R.layout.simple_list_item_1, new ArrayList<String>()) {
            @Override
            public View getView(int pos, View convert, ViewGroup parent) {
                TextView v = (TextView) super.getView(pos, convert, parent);
                v.setTextColor(pos == 0 ? Theme.MEAS : Theme.STN);
                return v;
            }
        };
        list.setAdapter(adapter);
        filter("");
        search.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int a, int b, int c) {}

            @Override
            public void onTextChanged(CharSequence s, int a, int b, int c) {}

            @Override
            public void afterTextChanged(Editable s) {
                filter(s.toString());
            }
        });
        list.setOnItemClickListener(new AdapterView.OnItemClickListener() {
            @Override
            public void onItemClick(AdapterView<?> parent, View view, int pos, long rowId) {
                done(pos == 0 ? "" : shown.get(pos - 1).code);
            }
        });
        col.addView(list, new LinearLayout.LayoutParams(-1, 0, 1f));
        // Eigen laag voor de systeembalken: fitsSystemWindows vervangt de eigen marges van een view
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Theme.BG);
        root.setFitsSystemWindows(true);
        root.addView(col, new FrameLayout.LayoutParams(-1, -1));
        setContentView(root);
    }

    /** Rij knoppen met uren. Een oudere widget kan een aantal hebben dat er niet bij staat: dat komt er dan bij. */
    private LinearLayout keuze(int[] opties, int nu, final boolean isTerug, float dp) {
        boolean bekend = false;
        for (int u : opties) bekend |= u == nu;
        final int[] uren = bekend ? opties : new int[opties.length + 1];
        if (!bekend) {
            System.arraycopy(opties, 0, uren, 0, opties.length);
            uren[opties.length] = nu;
            java.util.Arrays.sort(uren);
        }
        LinearLayout seg = new LinearLayout(this);
        final TextView[] opts = new TextView[uren.length];
        int sel = 0;
        for (int k = 0; k < uren.length; ++k) {
            final int kk = k;
            if (uren[k] == nu) sel = k;
            TextView o = new TextView(this);
            o.setText(L.t("{0} u", uren[k]));
            o.setGravity(Gravity.CENTER);
            o.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14);
            o.setPadding(0, (int) (8 * dp), 0, (int) (8 * dp));
            o.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    if (isTerug) terug = uren[kk];
                    else vooruit = uren[kk];
                    select(opts, kk);
                }
            });
            opts[k] = o;
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -2, 1f);
            lp.setMargins((int) (2 * dp), 0, (int) (2 * dp), 0);
            seg.addView(o, lp);
        }
        select(opts, sel);
        return seg;
    }

    private TextView label(String s, float dp) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextColor(Theme.DIM);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14);
        t.setPadding(0, (int) (18 * dp), 0, (int) (6 * dp));
        return t;
    }

    private void select(TextView[] opts, int sel) {
        for (int k = 0; k < opts.length; ++k) {
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(10 * getResources().getDisplayMetrics().density);
            bg.setColor(k == sel ? Theme.DONE : Theme.BTN);
            Theme.rand(bg, k == sel, getResources().getDisplayMetrics().density);
            opts[k].setBackground(bg);
            opts[k].setTextColor(k == sel ? Theme.TEXT : Theme.STN);
            opts[k].setSelected(k == sel);
        }
    }

    private void filter(String q) {
        q = MainActivity.zoekVorm(q.trim());
        shown.clear();
        for (Stations.Station s : all) {
            if (q.isEmpty() || MainActivity.zoekVorm(s.naam).contains(q) || s.code.contains(q)) shown.add(s);
        }
        adapter.clear();
        adapter.add(L.t("Automatisch (dichtstbij)"));
        for (Stations.Station s : shown) adapter.add(s.naam);
        adapter.notifyDataSetChanged();
    }

    private void done(String code) {
        WaterWidget.save(this, id, code, terug, vooruit);
        final int wid = id;
        final android.content.Context app = getApplicationContext();
        new Thread(new Runnable() {
            @Override
            public void run() {
                WaterWidget.init(app);
                int kind = WaterWidget.kindOf(app, wid);
                if (kind >= 0) WaterWidget.refresh(app, AppWidgetManager.getInstance(app), wid, kind, true);
                WaterWidget.planTik(app);
            }
        }, "widget").start();
        setResult(RESULT_OK, new Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id));
        finish();
    }
}
