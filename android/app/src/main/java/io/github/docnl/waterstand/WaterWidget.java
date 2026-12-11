package io.github.docnl.waterstand;

import android.Manifest;
import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.location.Location;
import android.location.LocationManager;
import android.os.Bundle;
import android.view.View;
import android.widget.RemoteViews;

/**
 * Widgets op het beginscherm: klein met de waterstand en hoog- en laagwater, klein met een
 * grafiekje, en breed met waterstand, grafiek en hoog- en laagwater. Elke widget heeft een eigen
 * meetpunt (automatisch het dichtstbijzijnde, of vast gekozen) en de grafiek een eigen bereik,
 * te kiezen bij het plaatsen. Zelfde opzet als de widgets van de iOS-app.
 *
 * Android ververst een widget hooguit elke 30 minuten; staat de app open, dan worden widgets
 * met hetzelfde meetpunt bijgewerkt na elke verversing van de app (uit de cache, zonder netwerk).
 */
public abstract class WaterWidget extends AppWidgetProvider {
    static final int GETAL = 0, GRAFIEK = 1, BREED = 2;

    abstract int kind();

    public static final class Getal extends WaterWidget {
        @Override
        int kind() {
            return GETAL;
        }
    }

    public static final class Grafiek extends WaterWidget {
        @Override
        int kind() {
            return GRAFIEK;
        }
    }

    public static final class Breed extends WaterWidget {
        @Override
        int kind() {
            return BREED;
        }
    }

    static final Class<?>[] CLASSES = {Getal.class, Grafiek.class, Breed.class};

    // ---- Instellingen per widget --------------------------------------------------------

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("widgets", Context.MODE_PRIVATE);
    }

    /** Meetpuntcode van een widget; leeg = automatisch. */
    static String code(Context c, int id) {
        return prefs(c).getString("code_" + id, "");
    }

    /** Uren terug en vooruit van de grafiek; 0 = standaard (klein 6, breed 12). */
    static int uren(Context c, int id) {
        return prefs(c).getInt("uren_" + id, 0);
    }

    static void save(Context c, int id, String code, int uren) {
        prefs(c).edit().putString("code_" + id, code).putInt("uren_" + id, uren).apply();
    }

    @Override
    public void onDeleted(Context c, int[] ids) {
        SharedPreferences.Editor e = prefs(c).edit();
        for (int id : ids) e.remove("code_" + id).remove("uren_" + id);
        e.apply();
    }

    // ---- Verversen -----------------------------------------------------------------------

    /** Meetpunten, landen en cache zoals in de app; ook als alleen de widget draait. */
    static void init(Context c) {
        Taal.pasToe(c);
        if (Pegel.file == null) Pegel.file = new java.io.File(c.getFilesDir(), "pegel-meetpunten.json");
        if (Cache.dir == null) Cache.dir = new java.io.File(c.getCacheDir(), "waterdata");
        SharedPreferences p = c.getSharedPreferences("waterstand", Context.MODE_PRIVATE);
        Stations.setActive(p.getBoolean("land_" + Stations.NL, true), p.getBoolean("land_" + Stations.DE, false),
                p.getBoolean("land_" + Stations.BE, false));
    }

    @Override
    public void onUpdate(final Context context, final AppWidgetManager mgr, final int[] ids) {
        final PendingResult pending = goAsync();
        final Context app = context.getApplicationContext();
        new Thread(new Runnable() {
            @Override
            public void run() {
                try {
                    init(app);
                    for (int id : ids) refresh(app, mgr, id, kind(), true);
                } finally {
                    pending.finish();
                }
            }
        }, "widget").start();
    }

    @Override
    public void onAppWidgetOptionsChanged(final Context context, final AppWidgetManager mgr, final int id, Bundle o) {
        // Ander formaat: opnieuw tekenen uit de cache
        final PendingResult pending = goAsync();
        final Context app = context.getApplicationContext();
        new Thread(new Runnable() {
            @Override
            public void run() {
                try {
                    init(app);
                    refresh(app, mgr, id, kind(), false);
                } finally {
                    pending.finish();
                }
            }
        }, "widget").start();
    }

    /** Alle widgets van alle soorten opnieuw tekenen (fetch = ook ophalen). Niet op de hoofdthread. */
    static void refreshAll(Context c, boolean fetch, String onlyCode) {
        init(c);
        AppWidgetManager mgr = AppWidgetManager.getInstance(c);
        for (int k = 0; k < CLASSES.length; ++k) {
            for (int id : mgr.getAppWidgetIds(new ComponentName(c, CLASSES[k]))) {
                if (onlyCode != null && !onlyCode.equals(code(c, id))) continue;
                refresh(c, mgr, id, k, fetch);
            }
        }
    }

    /** Soort van een widget, of -1. */
    static int kindOf(Context c, int id) {
        AppWidgetManager mgr = AppWidgetManager.getInstance(c);
        android.appwidget.AppWidgetProviderInfo info = mgr.getAppWidgetInfo(id);
        if (info == null) return -1;
        for (int k = 0; k < CLASSES.length; ++k) if (info.provider.getClassName().equals(CLASSES[k].getName())) return k;
        return -1;
    }

    static void refresh(Context c, AppWidgetManager mgr, int id, int kind, boolean fetch) {
        String code = code(c, id);
        boolean auto = code.isEmpty();
        double lat = Double.NaN, lon = Double.NaN;
        Stations.Station st;
        if (auto) {
            double[] loc = location(c);
            if (loc != null) {
                lat = loc[0];
                lon = loc[1];
            }
            st = loc != null ? Stations.nearest(lat, lon) : null;
        } else {
            st = Stations.find(code);
        }
        long now = System.currentTimeMillis() / 1000L;
        WidgetRender.Entry e = new WidgetRender.Entry();
        e.now = now;
        e.uren = uren(c, id);
        e.station = st;
        if (st == null) {
            e.melding = auto ? L.t("Geen locatie. Open de app, of kies een meetpunt bij de widget.")
                    : L.t("Meetpunt onbekend. Kies een ander meetpunt.");
        } else {
            WaterData cached = Cache.load(st.code, now);
            if (fetch) {
                try {
                    Rws.Result r = cached != null && Rws.canUpdate(cached, now)
                            ? new Rws.Result(st, Rws.update(st, cached, now))
                            : Rws.fetchWithFallback(st, auto, lat, lon, now);
                    Cache.save(new Cache.Snapshot(r.data, r.station.code));
                    e.station = r.station;
                    e.data = r.data;
                } catch (Exception ex) {
                    // Geen verbinding: de laatst bekende gegevens als die er zijn
                    e.data = cached;
                    if (cached == null) e.melding = L.t("Geen verbinding");
                }
            } else {
                e.data = cached;
                if (cached == null) e.melding = L.t("Ophalen…");
            }
        }
        draw(c, mgr, id, kind, e, auto);
    }

    private static void draw(Context c, AppWidgetManager mgr, int id, int kind, WidgetRender.Entry e, boolean auto) {
        Bundle o = mgr.getAppWidgetOptions(id);
        boolean portrait = c.getResources().getConfiguration().orientation
                != android.content.res.Configuration.ORIENTATION_LANDSCAPE;
        int wDp = o.getInt(portrait ? AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH : AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH);
        int hDp = o.getInt(portrait ? AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT : AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT);
        if (wDp <= 0) wDp = kind == BREED ? 250 : 110;
        if (hDp <= 0) hDp = 110;
        float density = c.getResources().getDisplayMetrics().density;
        // Niet groter dan nodig: RemoteViews heeft een grens aan de grootte van een bitmap
        float scale = Math.min(density, (float) Math.sqrt(1400000.0 / (wDp * (double) hDp)));
        Bitmap bmp = WidgetRender.render(kind, e, wDp, hDp, scale);
        RemoteViews rv = new RemoteViews(c.getPackageName(), R.layout.widget);
        rv.setImageViewBitmap(R.id.widget_image, bmp);
        rv.setViewVisibility(R.id.widget_text, View.GONE);
        // Tik opent de app; bij een vast meetpunt meteen bij dat meetpunt
        Intent open = new Intent(c, MainActivity.class);
        open.setAction("io.github.docnl.waterstand.WIDGET_" + id);
        open.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        if (!auto && e.station != null) open.putExtra(MainActivity.EXTRA_STATION, e.station.code);
        rv.setOnClickPendingIntent(R.id.widget_root, PendingIntent.getActivity(c, id, open,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        mgr.updateAppWidget(id, rv);
    }

    /** Locatie voor een widget met automatisch meetpunt: laatst bekende van Android, anders die van de app. */
    @SuppressWarnings("MissingPermission")
    static double[] location(Context c) {
        boolean perm = c.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                || c.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED;
        if (perm) {
            try {
                LocationManager lm = (LocationManager) c.getSystemService(Context.LOCATION_SERVICE);
                Location best = null;
                for (String p : lm.getProviders(true)) {
                    Location l = lm.getLastKnownLocation(p);
                    if (l != null && (best == null || l.getTime() > best.getTime())) best = l;
                }
                if (best != null) return new double[] {best.getLatitude(), best.getLongitude()};
            } catch (RuntimeException ignored) {
                // dan die van de app
            }
        }
        SharedPreferences p = c.getSharedPreferences("waterstand", Context.MODE_PRIVATE);
        if (!p.contains("lat")) return null;
        return new double[] {Double.longBitsToDouble(p.getLong("lat", 0)), Double.longBitsToDouble(p.getLong("lon", 0))};
    }
}
