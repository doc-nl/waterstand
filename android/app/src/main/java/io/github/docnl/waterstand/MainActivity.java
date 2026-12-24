package io.github.docnl.waterstand;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.net.Uri;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.InsetDrawable;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.Layout;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.TextUtils;
import android.text.style.ForegroundColorSpan;
import android.text.style.RelativeSizeSpan;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.ArrayAdapter;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import java.util.TimeZone;
import java.util.concurrent.ExecutorService;

/**
 * Hoofdscherm: waterstand van het dichtstbijzijnde (of gekozen) meetpunt van Rijkswaterstaat,
 * met grafiek, hoog- en laagwater, opzet en maan. Opmaak zoals op het ronde ESP32-scherm.
 */
public class MainActivity extends Activity {
    /** Widgets op het beginscherm; false tot die er zijn. */
    static final boolean WIDGETS = true;
    /** Meetpuntcode in de intent van een widget met een vast meetpunt. */
    static final String EXTRA_STATION = "station";
    private static final long REFRESH_MS = 5 * 60 * 1000L;  // Rijkswaterstaat meet elke 10 minuten
    private static final long RETRY_MS = 60 * 1000L;
    private static final int MAX_HOURS = 48, DEFAULT_HOURS = 12;
    /** Standen voor uren terug/vooruit: per uur tot 12, daarna grotere stappen. */
    private static final int[] HOUR_STEPS = {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 18, 24, 36, 48};

    private enum Kind { INFO, WARNING, ERROR }

    /** Alleen voor schermafdrukken in tests: vaste tijd in ms (0 = echte klok). */
    static long clockOverrideMs = 0;

    static long nowMs() {
        return clockOverrideMs != 0 ? clockOverrideMs : System.currentTimeMillis();
    }

    private SharedPreferences prefs;
    private final Handler handler = new Handler(Looper.getMainLooper());
    /**
     * Werk op de achtergrond, een voor een. Komt er na onDestroy nog een antwoord binnen (app net gesloten of
     * taal gewisseld), dan wordt nieuw werk stil overgeslagen in plaats van een RejectedExecutionException.
     */
    private final ExecutorService executor = new java.util.concurrent.ThreadPoolExecutor(1, 1, 0, java.util.concurrent.TimeUnit.SECONDS,
            new java.util.concurrent.LinkedBlockingQueue<Runnable>(), new java.util.concurrent.ThreadPoolExecutor.DiscardPolicy());

    private WaterData shown;
    /** Meetpunt waar `shown` bij hoort (ook als het uit de cache komt), of null. */
    private Stations.Station shownFor;
    /** Watertemperatuur en afvoer (zie Extra.java); null = nog niet opgehaald. */
    private Extra.Info extra;
    private String extraFor = "";
    private boolean extraFetching;
    /** Temperatuur en afvoer per meetpunt in het geheugen, zodat de regel bij vegen meteen staat. */
    private final java.util.Map<String, Extra.Info> extraCache = new java.util.HashMap<>();
    private TextView tvExtra;
    private Stations.Station station;
    private TextView tvUnit;
    private boolean germanLoading;
    private String germanError;
    private Stations.Station autoReplaced;  // dichtstbijzijnde meetpunt dat geen metingen gaf
    private double homeLat = Double.NaN, homeLon = Double.NaN;
    private int hoursBack, hoursAhead, warnMode, customLevel, nightMode;
    private String statusText = "";
    private Kind statusKind = Kind.INFO;
    private String toast;
    private long toastUntil;
    private long lastFetch;
    private boolean fetching;
    private int fetchGeneration;
    private boolean resumed;

    private float dp;
    private TextView tvStation, tvStatus, tvNum, tvTrend, tvMoon, tvFcst, tvAstro, tvOpzet, tvExt, tvAgger;
    private LinearLayout legend;
    private View swFcst, swAstro;
    private TextView tvNote, tvDepth;
    private MoonView moon;
    private ChartView chart;
    private FrameLayout root;
    private View moonScreen;

    // ---- Levenscyclus -----------------------------------------------------------------------

    @Override
    protected void attachBaseContext(Context base) {
        super.attachBaseContext(base);
        Taal.zetVenstertaal(this, base);
    }

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        Taal.pasToe(this);
        dp = getResources().getDisplayMetrics().density;
        prefs = getSharedPreferences("waterstand", MODE_PRIVATE);
        // Nieuwe sleutels (versie 2.0): de oude keuzes van de tik-zoomstanden vervallen
        hoursBack = clampHours(prefs.getInt("back2", DEFAULT_HOURS));
        hoursAhead = clampHours(prefs.getInt("ahead2", DEFAULT_HOURS));
        warnMode = prefs.getInt("warn", WARN_RWS);
        customLevel = prefs.getInt("warnCustom", isCustom(warnMode) ? warnMode : 200);
        nightMode = Math.max(0, Math.min(2, prefs.getInt("night", 0)));
        double[] plek = Plek.laad(this);
        if (plek != null) {
            homeLat = plek[0];
            homeLon = plek[1];
        }
        shown = new WaterData(nowMs() / 1000L);
        Pegel.file = new java.io.File(getFilesDir(), "pegel-meetpunten.json");
        Cache.dir = new java.io.File(getCacheDir(), "waterdata");
        Cache.extraDir = new java.io.File(getCacheDir(), "waterextra");
        GetijKalender.dir = new java.io.File(getCacheDir(), "getijkalender");
        try {
            // Kaarttegels bewaren (vraagt de gebruiksregels van OpenStreetMap)
            if (android.net.http.HttpResponseCache.getInstalled() == null) {
                android.net.http.HttpResponseCache.install(new java.io.File(getCacheDir(), "http"), 30L * 1024 * 1024);
            }
        } catch (java.io.IOException ignored) {
        }
        applyLands();

        getWindow().setStatusBarColor(Theme.BG);
        getWindow().setNavigationBarColor(Theme.BG);
        applyKeepScreenOn();
        buildUi();
        openFromWidget(getIntent());
        chooseStation();
        render();
        loadGermanStations();

        if (!hasLocationPermission()) {
            requestPermissions(new String[] {Manifest.permission.ACCESS_COARSE_LOCATION}, 1);
        } else {
            updateLocation();
        }
        Melding.planAchtergrond(this);
    }

    /** Tik op een widget met een vast meetpunt: dat meetpunt kiezen (zoals op iOS). */
    private boolean openFromWidget(Intent i) {
        String code = i != null ? i.getStringExtra(EXTRA_STATION) : null;
        if (code == null || Stations.find(code) == null) return false;
        if (station != null && code.equals(station.code)) return false;
        prefs.edit().putString("station", code).apply();
        return true;
    }

    @Override
    protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        setIntent(i);
        if (openFromWidget(i)) {
            chooseStation();
            render();
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        resumed = true;
        naamRegels();  // animaties kunnen intussen aan of uit gezet zijn
        handler.post(ticker);
        if (reopenSettings) {
            reopenSettings = false;
            openSettings();
        }
    }

    /** Na het wisselen van taal wordt de activity opnieuw opgebouwd; daarna de instellingen weer openen. */
    private static boolean reopenSettings;

    @Override
    protected void onPause() {
        super.onPause();
        resumed = false;
        handler.removeCallbacks(ticker);
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        executor.shutdownNow();
        handler.removeCallbacksAndMessages(null);
    }

    /** Terug-gebaar sluit het maanscherm. Vanaf Android 13 via OnBackInvokedCallback
     *  (bij targetSdk 36 roept Android onBackPressed niet meer aan). */
    private Object moonBack;

    private void setMoonBack(boolean on) {
        if (Build.VERSION.SDK_INT < 33) return;
        android.window.OnBackInvokedDispatcher d = getOnBackInvokedDispatcher();
        if (on && moonBack == null) {
            android.window.OnBackInvokedCallback cb = new android.window.OnBackInvokedCallback() {
                @Override
                public void onBackInvoked() {
                    if (kalenderScreen != null) kalenderScreen.back();
                    else closeMoon();
                }
            };
            d.registerOnBackInvokedCallback(android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT, cb);
            moonBack = cb;
        } else if (!on && moonBack != null) {
            d.unregisterOnBackInvokedCallback((android.window.OnBackInvokedCallback) moonBack);
            moonBack = null;
        }
    }

    @Override
    public void onBackPressed() {
        if (kalenderScreen != null) {
            kalenderScreen.back();
            return;
        }
        if (moonScreen != null) {
            closeMoon();
            return;
        }
        super.onBackPressed();
    }

    /** Elke 30 seconden: status bijwerken en zo nodig verversen. */
    private final Runnable ticker = new Runnable() {
        @Override
        public void run() {
            long now = nowMs();
            long wait = shown.valid && statusKind != Kind.ERROR ? REFRESH_MS : RETRY_MS;
            if (!fetching && station != null && now - lastFetch >= wait) fetch();
            renderStatus();
            renderTides();
            renderMoon();
            if (resumed) handler.postDelayed(this, 30 * 1000L);
        }
    };

    // ---- Meetpunt en locatie ----------------------------------------------------------------

    private boolean autoStation() {
        return prefs.getString("station", "").isEmpty();
    }

    /** Ook meetpunten met alleen een meting (meren, kanalen, sluizen) tonen. Standaard uit. */
    static final String MAKER = "Marc Elvery";
    /** Uitleg van Rijkswaterstaat over waterdata (Centraal Toegangspunt Data). */
    static final String RWS_DATA_URL = "https://rijkswaterstaatdata.nl/onze-data/waterdata/";
    static final String REPO_URL = "https://github.com/doc-nl/waterstand";

    private String versionName() {
        try {
            return getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
        } catch (Exception e) {
            return "?";
        }
    }

    private boolean showBare() {
        return prefs.getBoolean("bare", false);
    }

    private boolean hasHome() {
        return !Double.isNaN(homeLat);
    }

    // ---- Landen -----------------------------------------------------------------------------

    boolean landOn(String land) {
        return prefs.getBoolean("land_" + land, Stations.NL.equals(land));
    }

    private void applyLands() {
        Stations.setActive(landOn(Stations.NL), landOn(Stations.DE), landOn(Stations.BE));
    }

    /** Land aan of uit; minstens een land blijft aan. Van een land dat uit staat wordt niets opgehaald. */
    private boolean setLand(String land, boolean on) {
        if (!on) {
            boolean other = false;
            for (String l : Stations.LANDEN) if (!l.equals(land) && landOn(l)) other = true;
            if (!other) return false;
        }
        prefs.edit().putBoolean("land_" + land, on).apply();
        applyLands();
        chooseStation();
        render();
        if (on && Stations.DE.equals(land)) loadGermanStations();
        return true;
    }

    /** Haalt de Duitse meetpuntenlijst als Duitsland aan staat en de lijst ontbreekt of ouder is dan een week. */
    private void loadGermanStations() {
        if (!landOn(Stations.DE) || !Pegel.needsRefresh() || germanLoading) return;
        germanLoading = true;
        germanError = null;
        executor.execute(new Runnable() {
            @Override
            public void run() {
                String err = null;
                try {
                    Pegel.refreshStations();
                } catch (Exception e) {
                    err = e instanceof Rws.RwsException ? e.getMessage() : L.t("Geen verbinding met {0}", "PEGELONLINE");
                }
                final String error = err;
                handler.post(new Runnable() {
                    @Override
                    public void run() {
                        germanLoading = false;
                        germanError = error;
                        applyLands();
                        chooseStation();
                        render();
                    }
                });
            }
        });
    }

    private static String bron(Stations.Station s) {
        return Stations.DE.equals(s.land) ? "PEGELONLINE" : Stations.BE.equals(s.land) ? "HIC" : "Rijkswaterstaat";
    }

    /** Kiest het meetpunt: vast gekozen, of het dichtstbijzijnde bij de bekende locatie. */
    private void chooseStation() {
        Stations.Station st = autoStation() ? (hasHome() ? Stations.nearest(homeLat, homeLon, showBare()) : null)
                : Stations.find(prefs.getString("station", ""));
        if (st != null && !landOn(st.land)) st = null;  // land staat uit: niets meer ophalen
        if (st == null && !autoStation() && hasHome()) st = Stations.nearest(homeLat, homeLon, showBare());
        // Automatisch gekozen meetpunt zonder metingen is al vervangen door een buur: die houden
        if (autoStation() && st != null && st == autoReplaced && station != null) st = station;
        boolean changed = st != station;
        station = st;
        if (tvUnit != null) tvUnit.setText(unitShown());
        if (changed) {
            fetchGeneration++;
            // Uit de cache: de grafiek staat meteen, verversen haalt daarna alleen het nieuwe stuk
            WaterData cached = st != null ? Cache.load(st.code, nowMs() / 1000L) : null;
            shown = cached != null ? cached : new WaterData(nowMs() / 1000L);
            shownFor = cached != null ? st : null;
            Extra.Info ce = st != null ? bewaardeExtra(st.code) : null;
            if (ce != null) {
                extra = ce;
                extraFor = st.code;
            } else {
                extra = null;  // niet even de waarden van het vorige meetpunt
                extraFor = "";
            }
            statusText = "";
            statusKind = Kind.INFO;
            render();
            if (station != null) fetch();
            // Getijkalender open: die volgt het nieuwe meetpunt (gekozen vanuit de kalender)
            if (kalenderScreen != null) kalenderScreen.setStation(kalenderStation(), station);
        }
        if (station == null) {
            setStatus(hasLocationPermission() ? L.t("Locatie zoeken… of tik hier om een meetpunt te kiezen")
                    : L.t("Tik hier om een meetpunt te kiezen"), Kind.WARNING);
        }
    }

    private boolean hasLocationPermission() {
        return checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED;
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] permissions, int[] results) {
        if (code == 2) {  // meldingen
            boolean ok = results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED;
            if (ok) {
                setMelding(true);
            } else {
                showToast(L.t("Meldingen staan uit voor Waterstand in de instellingen van Android"));
                if (meldingRefresh != null) meldingRefresh.run();
            }
            return;
        }
        if (hasLocationPermission()) {
            updateLocation();
        } else if (station == null) {
            pickStation();
        }
    }

    @SuppressWarnings({"deprecation", "MissingPermission"})
    private void updateLocation() {
        if (!hasLocationPermission()) return;
        final LocationManager lm = (LocationManager) getSystemService(Context.LOCATION_SERVICE);
        if (lm == null) return;
        Location best = null;
        try {
            for (String p : lm.getProviders(true)) {
                Location l = lm.getLastKnownLocation(p);
                if (l != null && (best == null || l.getTime() > best.getTime())) best = l;
            }
        } catch (SecurityException ignored) {
            // geen toestemming meer
        }
        if (best != null) setHome(best.getLatitude(), best.getLongitude());

        // Daarnaast een verse plaatsbepaling (een keer)
        String provider = lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER) ? LocationManager.NETWORK_PROVIDER
                : lm.isProviderEnabled(LocationManager.GPS_PROVIDER) ? LocationManager.GPS_PROVIDER : null;
        if (provider == null) {
            if (best == null && station == null) {
                setStatus(L.t("Locatie staat uit: tik hier om een meetpunt te kiezen"), Kind.WARNING);
            }
            return;
        }
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                lm.getCurrentLocation(provider, null, getMainExecutor(), new java.util.function.Consumer<Location>() {
                    @Override
                    public void accept(Location l) {
                        if (l != null) setHome(l.getLatitude(), l.getLongitude());
                    }
                });
            } else {
                lm.requestSingleUpdate(provider, new LocationListener() {
                    @Override
                    public void onLocationChanged(Location l) {
                        setHome(l.getLatitude(), l.getLongitude());
                    }

                    @Override
                    public void onStatusChanged(String p, int s, Bundle b) {}

                    @Override
                    public void onProviderEnabled(String p) {}

                    @Override
                    public void onProviderDisabled(String p) {}
                }, Looper.getMainLooper());
            }
        } catch (SecurityException | IllegalArgumentException ignored) {
            // provider verdwenen of geen toestemming
        }
    }

    private void setHome(double lat, double lon) {
        homeLat = lat;
        homeLon = lon;
        Plek.bewaar(this, lat, lon);
        chooseStation();
        renderStatus();
    }

    // ---- Ophalen ----------------------------------------------------------------------------

    private void fetch() {
        if (station == null) return;
        fetching = true;
        lastFetch = nowMs();
        final Stations.Station requested = station;
        final boolean auto = autoStation();
        final double lat = homeLat, lon = homeLon;
        final int generation = fetchGeneration;
        if (!shown.valid) setStatus(L.t("Gegevens ophalen…"), Kind.INFO);
        // Alleen het nieuwe stuk ophalen als de getoonde gegevens bij dit meetpunt horen en vers genoeg zijn
        final WaterData bekend = shownFor == requested && shown.valid ? shown : null;
        final WaterData prev = Rws.canUpdate(shown, nowMs() / 1000L) ? bekend : null;
        executor.execute(new Runnable() {
            @Override
            public void run() {
                Rws.Result d = null;
                String error = null;
                try {
                    long n = nowMs() / 1000L;
                    d = prev != null ? new Rws.Result(requested, Rws.update(requested, prev, n))
                            : Rws.fetchWithFallback(requested, auto, lat, lon, n, bekend);
                    final Cache.Snapshot snap = new Cache.Snapshot(d.data, d.station.code);
                    Rws.POOL.execute(new Runnable() {
                        @Override
                        public void run() {
                            Cache.save(snap);
                            // Widgets met dit meetpunt meteen bijwerken (uit de cache, zonder netwerk)
                            try {
                                WaterWidget.refreshAll(getApplicationContext(), false, snap.code);
                            } catch (RuntimeException ignored) {
                                // widgets zijn bijzaak
                            }
                        }
                    });
                } catch (Exception e) {
                    error = e instanceof Rws.RwsException ? L.t("Ophalen mislukt ({0})", e.getMessage())
                            : e instanceof java.net.UnknownHostException ? L.t("Geen internetverbinding")
                            : e instanceof java.net.SocketTimeoutException ? L.t("{0} reageert niet", bron(requested))
                            : L.t("Geen verbinding met {0}", bron(requested));
                }
                final Rws.Result result = d;
                final String err = error;
                handler.post(new Runnable() {
                    @Override
                    public void run() {
                        fetching = false;
                        if (generation != fetchGeneration) return;  // intussen ander meetpunt gekozen
                        if (result != null) {
                            autoReplaced = result.station != requested ? requested : null;
                            station = result.station;  // automatisch: eventueel een meetpunt met metingen
                            shown = result.data;
                            shownFor = result.station;
                            statusText = "";
                            statusKind = Kind.INFO;
                            render();
                            fetchExtra();
                            herplanMeldingen();
                        } else {
                            setStatus(err, Kind.ERROR);
                        }
                    }
                });
            }
        });
    }

    /** Wat er bij de laatste keer ophalen gevraagd is, zodat een net aangezette schakelaar meteen ophaalt. */
    private boolean extraAskedRws, extraAskedWind;

    /**
     * Watertemperatuur, afvoer en wind: hooguit elke 15 minuten, of meteen bij een ander meetpunt
     * (of als een schakelaar net is aangezet en dat stukje nog ontbreekt).
     */
    private void fetchExtra() {
        final Stations.Station st = station;
        if (!extraOn() || st == null || extraFetching) return;
        // Temperatuur en Rijn/Maas-afvoer komen van Rijkswaterstaat: zeggen niets in België of Duitsland.
        // Wind (Open-Meteo) werkt overal.
        final boolean rws = st.isNl() && (tempOn() || flowOn());
        final boolean wind = windOn();
        if (!rws && !wind) {
            extra = null;
            extraFor = st.code;
            renderExtra();
            return;
        }
        final long t = nowMs() / 1000L;
        boolean missing = (wind && !extraAskedWind) || (rws && !extraAskedRws);
        if (st.code.equals(extraFor) && extra != null && t - extra.fetchedAt < 15 * 60 && !missing) return;
        if (!st.code.equals(extraFor)) {
            extra = bewaardeExtra(st.code);
            renderExtra();
        }
        extraFetching = true;
        executor.execute(new Runnable() {
            @Override
            public void run() {
                // Eigen thread (niet Rws.POOL): Extra.fetch zet zelf taken in die pool en wacht erop
                java.util.concurrent.FutureTask<Extra.Info> rwsPart = new java.util.concurrent.FutureTask<>(new java.util.concurrent.Callable<Extra.Info>() {
                    @Override
                    public Extra.Info call() {
                        return Extra.fetch(st.lat, st.lon, t, rws, false);
                    }
                });
                new Thread(rwsPart, "extra-rws").start();
                final Wind.Info w = wind ? Wind.fetch(st.lat, st.lon) : null;
                if (w != null) {
                    // Open-Meteo is meestal veel sneller dan Rijkswaterstaat: de wind alvast tonen
                    handler.post(new Runnable() {
                        @Override
                        public void run() {
                            if (station != st) return;
                            Extra.Info e = st.code.equals(extraFor) && extra != null ? extra : new Extra.Info();
                            if (e.fetchedAt == 0) e.fetchedAt = t;
                            e.wind = w;
                            extra = e;
                            extraFor = st.code;
                            renderExtra();
                        }
                    });
                }
                Extra.Info got;
                try {
                    got = rwsPart.get();
                } catch (Exception ex) {
                    got = new Extra.Info();
                    got.fetchedAt = t;
                }
                got.wind = w;
                final Extra.Info info = got;
                handler.post(new Runnable() {
                    @Override
                    public void run() {
                        extraFetching = false;
                        if (station != st) {
                            fetchExtra();  // ondertussen een ander meetpunt gekozen: dat was overgeslagen
                            return;
                        }
                        // Niets binnen (geen verbinding): houd wat er al stond, zolang dat niet te oud is
                        if (info.isEmpty() && st.code.equals(extraFor) && extra != null
                                && t - extra.fetchedAt < Cache.EXTRA_MAX_AGE_SECONDS) return;
                        extra = info;
                        extraFor = st.code;
                        extraAskedRws = rws;
                        extraAskedWind = wind;
                        if (!info.isEmpty()) {
                            extraCache.put(st.code, info);
                            Rws.POOL.execute(new Runnable() {
                                @Override
                                public void run() {
                                    Cache.saveExtra(info, st.code);
                                }
                            });
                        }
                        renderExtra();
                    }
                });
            }
        });
    }

    /** Temperatuur, afvoer en wind van eerder (geheugen of schijf), of null als dat er niet of te oud is. */
    private Extra.Info bewaardeExtra(String code) {
        long now = nowMs() / 1000L;
        Extra.Info e = extraCache.get(code);
        if (e == null) e = Cache.loadExtra(code, now);
        return e != null && now - e.fetchedAt < Cache.EXTRA_MAX_AGE_SECONDS ? e : null;
    }

    /** Watertemperatuur onder hoog- en laagwater tonen (standaard aan; oude instelling "extra" telt mee). */
    private boolean tempOn() {
        return prefs.getBoolean("extraTemp", prefs.getBoolean("extra", true));
    }

    /** Rivierafvoer onder hoog- en laagwater tonen (standaard aan; oude instelling "extra" telt mee). */
    private boolean flowOn() {
        return prefs.getBoolean("extraFlow", prefs.getBoolean("extra", true));
    }

    /** Wind bij het meetpunt onder hoog- en laagwater tonen (standaard aan). */
    private boolean windOn() {
        return prefs.getBoolean("extraWind", true);
    }

    /** Regel met watertemperatuur, afvoer en/of wind onder hoog- en laagwater tonen. */
    private boolean extraOn() {
        return tempOn() || flowOn() || windOn();
    }

    private void renderExtra() {
        if (tvExtra == null) return;
        boolean nl = station == null || station.isNl();
        java.util.List<SpannableStringBuilder> parts = new java.util.ArrayList<SpannableStringBuilder>();
        int firstFlow = -1;
        // TalkBack: hele zinnen in plaats van pijlen ("Rijn 2.027 m³/s, neemt af")
        java.util.List<String> spoken = new java.util.ArrayList<String>();
        if (extra != null) {
            if (tempOn() && extra.temp != null) {
                spoken.add(L.t("Watertemperatuur") + " " + Extra.celsius(extra.temp.value));
                SpannableStringBuilder p = new SpannableStringBuilder();
                span(p, L.t("Water") + " ", Theme.DIM);
                p.append(Extra.celsius(extra.temp.value));
                parts.add(p);
            }
            if (windOn() && extra.wind != null) {
                // Pijl waar de wind heen waait, zoals op een weerkaart
                SpannableStringBuilder p = new SpannableStringBuilder();
                span(p, L.t("Wind") + " ", Theme.DIM);
                p.append(Wind.shortText(extra.wind.now));
                parts.add(p);
                spoken.add(Wind.spoken(extra.wind.now));
            }
            if (flowOn()) for (Extra.Flow f : extra.flows) {
                if (firstFlow < 0) firstFlow = parts.size();
                SpannableStringBuilder p = new SpannableStringBuilder();
                span(p, L.t(f.river.label) + " ", Theme.DIM);
                p.append(Extra.flow(f.value)).append(" ").append(Extra.arrow(f.value, f.in24h));
                parts.add(p);
                String trend = Extra.arrowSpoken(f.value, f.in24h);
                spoken.add(L.t(f.river.label) + " " + Extra.flow(f.value) + (trend.isEmpty() ? "" : ", " + trend));
            }
        }
        if (!parts.isEmpty()) {
            // Alles op één regel als het past. Anders temperatuur en wind op de eerste regel en de
            // afvoer van Rijn en Maas samen op de volgende, zoals op de iPhone. Past ook dat niet
            // (smal toestel, grote letters), dan binnen zo'n groep op een nieuwe regel verder in
            // plaats van afkappen.
            int avail = tvExtra.getWidth() - tvExtra.getPaddingLeft() - tvExtra.getPaddingRight();
            if (avail <= 0) avail = getResources().getDisplayMetrics().widthPixels - px(32);
            String sep = "   " + Format.DOT + "   ";
            android.text.TextPaint paint = tvExtra.getPaint();
            float sepW = paint.measureText(sep), total = 0;
            for (SpannableStringBuilder p : parts) total += (total > 0 ? sepW : 0) + paint.measureText(p.toString());
            boolean split = total > avail && firstFlow > 0;
            SpannableStringBuilder sb = new SpannableStringBuilder();
            float lineW = 0;
            for (int i = 0; i < parts.size(); i++) {
                SpannableStringBuilder p = parts.get(i);
                float w = paint.measureText(p.toString());
                if (sb.length() == 0) {
                    lineW = w;
                } else if (!(split && i == firstFlow) && lineW + sepW + w <= avail) {
                    span(sb, sep, Theme.DIM);
                    lineW += sepW + w;
                } else {
                    sb.append("\n");
                    lineW = w;
                }
                sb.append(p);
            }
            tvExtra.setText(sb);
            tvExtra.setContentDescription(android.text.TextUtils.join(". ", spoken));
            tvExtra.setVisibility(View.VISIBLE);
        } else if (windOn() || ((tempOn() || flowOn()) && nl)) {
            // Ruimte vasthouden tot de gegevens er zijn, zodat de grafiek niet verspringt
            tvExtra.setText(" ");
            tvExtra.setVisibility(View.INVISIBLE);
        } else {
            tvExtra.setVisibility(View.GONE);
        }
    }

    /** Details bij de regel met watertemperatuur, wind en afvoer. */
    private void showExtra() {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setPadding(px(24), px(8), px(24), px(8));
        Extra.Info e = extra;
        if (e != null) {
            Extra.Temp t = e.temp;
            boolean nl = station == null || station.isNl();
            if (tempOn() && nl) extraTitle(box, L.t("Watertemperatuur"));
            if (!tempOn() || !nl) {
                // uitgezet in de instellingen
            } else if (t != null) {
                extraBig(box, Extra.celsius(t.value));
                extraLine(box, t.km < 1 ? L.t("gemeten bij {0}", t.place.naam)
                        : L.t("{0}, {1} km van {2}", t.place.naam, Format.km(t.km), station != null ? station.naam : L.t("het meetpunt")));
                extraLine(box, L.t("gemeten {0}", dayClock(t.time)));
                if (!Double.isNaN(t.change24h)) extraLine(box, L.t("{0} °C t.o.v. 24 uur eerder", Extra.signedCelsius(t.change24h)));
            } else {
                extraLine(box, L.t("Geen meetpunt met watertemperatuur binnen {0} km.", (int) Extra.MAX_TEMP_KM));
            }
            if (windOn()) windBlock(box, e.wind);
            if (flowOn()) for (Extra.Flow f : e.flows) {
                extraTitle(box, L.t("Afvoer {0} bij {1}", L.t(f.river.label), f.river.plaats));
                extraBig(box, Extra.flow(f.value) + " " + Extra.arrow(f.value, f.in24h));
                extraLine(box, L.t("gemeten {0}", dayClock(f.time)));
                if (!Double.isNaN(f.in24h)) extraLine(box, L.t("verwachting over 24 uur: {0}", Extra.flow(f.in24h)));
                if (!Double.isNaN(f.peak) && f.peak > f.value * 1.05)
                    extraLine(box, L.t("hoogste verwachting: {0} {1}", Extra.flow(f.peak), dayClock(f.peakTime)));
                if (Double.isNaN(f.in24h)) extraLine(box, L.t("geen verwachting beschikbaar"));
            }
            if (flowOn() && e.flows.isEmpty() && nl) extraNote(box, L.t("Afvoer van Rijn en Maas is nu niet beschikbaar."));
        } else {
            extraNote(box, L.t("Nog geen gegevens opgehaald."));
        }
        boolean nlSt = station == null || station.isNl();
        if (flowOn() && nlSt) extraNote(box, L.t("Afvoer is de hoeveelheid rivierwater die per seconde langskomt. Bij Lobith komt de Rijn Nederland binnen; bij Megen is de Maas al door Limburg en Brabant. Een hoge afvoer betekent hogere waterstanden langs de rivieren, en tot in de Biesbosch en rond Dordrecht vooral als dat samenvalt met hoog tij. Gemiddeld voert de Rijn bij Lobith zo'n 2.200 m³/s af, de Maas bij Megen zo'n 250 m³/s."));
        if ((tempOn() || flowOn()) && nlSt) extraNote(box, L.t("Bron: Rijkswaterstaat (Waterwebservices), metingen en verwachting."));
        if (windOn()) {
            // Open-Meteo vraagt een vermelding met link bij de getoonde data (CC BY 4.0)
            extraNote(box, L.t("Wind: weerdata door Open-Meteo.com (CC BY 4.0), een verwachting van het weermodel voor de locatie van het meetpunt, geen meting."));
            addSourceLink(box, "open-meteo.com", "https://open-meteo.com/");
        }
        ScrollView sv = new ScrollView(this);
        sv.addView(box);
        showStyled(Sluitknop.dialoog(new AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert)
                .setView(sv), this, windOn() ? L.t("Wind en water") : L.t("Temperatuur en afvoer")));
    }

    /** Wind bij het meetpunt, met de verwachting voor de komende uren. */
    private void windBlock(LinearLayout box, Wind.Info w) {
        extraTitle(box, L.t("Wind bij {0}", station != null ? station.naam : L.t("het meetpunt")));
        if (w == null) {
            extraLine(box, L.t("Wind is nu niet beschikbaar."));
            return;
        }
        Wind.Hour n = w.now;
        extraBig(box, Wind.headline(n));
        box.getChildAt(box.getChildCount() - 1).setContentDescription(Wind.spoken(n));
        if (Wind.bft(n.speed) > 0) extraLine(box, L.t("uit het {0}", Wind.richtingVoluit(n.from)));
        extraLine(box, Wind.speed(n.speed));
        extraLine(box, L.t("stoten tot {0} Bft, {1}", Wind.bft(n.gust), Wind.speed(n.gust)));
        extraLine(box, L.t("verwachting voor {0}", dayClock(n.t)));
        java.util.List<Wind.Hour> rows = Wind.outlook(w);
        if (!rows.isEmpty()) {
            extraTitle(box, L.t("Komende uren"));
            for (Wind.Hour h : rows) extraLine(box, Format.clock(h.t) + "   " + Wind.shortText(h));
        }
        Wind.Hour g = Wind.maxGust(w);
        if (g != null && Wind.bft(g.gust) > Wind.bft(n.gust))
            extraLine(box, L.t("zwaarste stoten: {0} Bft om {1}", Wind.bft(g.gust), Format.clock(g.t)));
    }

    private void extraTitle(LinearLayout box, String s) {
        TextView t = text(16, Theme.TEXT, Typeface.BOLD);
        t.setText(s);
        t.setPadding(0, px(16), 0, px(4));
        Theme.kop(t);
        box.addView(t);
    }

    private void extraBig(LinearLayout box, String s) {
        TextView t = text(32, Theme.MEAS, Typeface.NORMAL);
        t.setTypeface(Typeface.create("sans-serif-black", Typeface.NORMAL));
        t.setText(s);
        box.addView(t);
    }

    private void extraLine(LinearLayout box, String s) {
        TextView t = text(15, Theme.STN, Typeface.NORMAL);
        t.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        t.setText(s);
        t.setPadding(0, px(2), 0, 0);
        box.addView(t);
    }

    private void extraNote(LinearLayout box, String s) {
        TextView t = text(13, Theme.DIM, Typeface.NORMAL);
        t.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        t.setText(s);
        t.setPadding(0, px(16), 0, 0);
        box.addView(t);
    }

    // ---- Opbouw van het scherm --------------------------------------------------------------

    private Runnable nameScroll;

    /**
     * Laat een afgekapte meetpuntnaam één keer doorschuiven; false als de naam al past.
     * Staan animaties in Android uit, dan schuift er niets en staat een lange naam op twee regels.
     */
    boolean scrollNameOnce() {
        if (Theme.minderBeweging()) return false;  // dan staat een lange naam op twee regels
        if (nameScroll != null) return true;
        final TextView t = tvStation;
        CharSequence txt = t.getText();
        float avail = t.getWidth() - t.getPaddingLeft() - t.getPaddingRight();
        final int over = (int) Math.ceil(t.getPaint().measureText(txt, 0, txt.length()) - avail);
        if (avail <= 0 || over <= 0) return false;
        t.setEllipsize(null);
        t.setHorizontallyScrolling(true);
        t.setGravity(Gravity.START | Gravity.CENTER_VERTICAL);
        t.scrollTo(0, 0);
        // heen met ongeveer 60 dp per seconde, 1,5 s stil, dan terug naar het begin
        final long move = Math.max(1200, (long) (over / getResources().getDisplayMetrics().density / 60f * 1000));
        final long hold = 1500, start = android.os.SystemClock.uptimeMillis() + 400;
        nameScroll = new Runnable() {
            @Override
            public void run() {
                long e = android.os.SystemClock.uptimeMillis() - start;
                int x;
                if (e <= 0) x = 0;
                else if (e < move) x = (int) (over * e / move);
                else if (e < move + hold) x = over;
                else if (e < 2 * move + hold) x = (int) (over * (2 * move + hold - e) / move);
                else {
                    t.scrollTo(0, 0);
                    t.setHorizontallyScrolling(false);
                    t.setGravity(Gravity.CENTER);
                    t.setEllipsize(TextUtils.TruncateAt.END);
                    nameScroll = null;
                    return;
                }
                t.scrollTo(x, 0);
                handler.postDelayed(this, 16);
            }
        };
        handler.post(nameScroll);
        return true;
    }

    /** Lange naam op één regel (die bij een tik doorschuift), of op twee regels als animaties uit staan. */
    private void naamRegels() {
        if (nameScroll != null) return;
        boolean twee = Theme.minderBeweging();
        tvStation.setSingleLine(!twee);
        if (twee) tvStation.setMaxLines(2);
        tvStation.setEllipsize(TextUtils.TruncateAt.END);
    }

    /** Tekst die eruitziet als een link (blauw, onderstreept). */
    private static CharSequence link(String s) {
        SpannableStringBuilder b = new SpannableStringBuilder(s);
        b.setSpan(new ForegroundColorSpan(Theme.MEAS), 0, s.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        b.setSpan(new android.text.style.UnderlineSpan(), 0, s.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        return b;
    }

    private TextView text(float sp, int color, int style) {
        TextView t = new TextView(this);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp * tekstFactor);
        t.setTextColor(color);
        t.setTypeface(Typeface.create("sans-serif-medium", style));
        t.setIncludeFontPadding(false);
        return t;
    }

    private int px(float dips) {
        return Math.round(dips * dp);
    }

    /**
     * Op het hoofdscherm groeit de tekst mee tot 130%, net als op de iPhone (125%). Daarboven bleef
     * er staand geen ruimte over voor de grafiek. De andere schermen kunnen scrollen en volgen de
     * lettergrootte van het toestel helemaal.
     */
    static final float MAX_HOOFD = 1.3f;
    private float tekstFactor = 1f;

    private void buildUi() {
        tekstFactor = Math.min(1f, MAX_HOOFD / getResources().getConfiguration().fontScale);
        root = new FrameLayout(this);
        root.setBackgroundColor(Theme.BG);
        root.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() {
            @Override
            @SuppressWarnings("deprecation")
            public WindowInsets onApplyWindowInsets(View v, WindowInsets in) {
                v.setPadding(in.getSystemWindowInsetLeft(), in.getSystemWindowInsetTop(),
                        in.getSystemWindowInsetRight(), in.getSystemWindowInsetBottom());
                return in.consumeSystemWindowInsets();
            }
        });

        // Liggend met grote letters of op een klein toestel is het krap in de linkerkolom
        final boolean liggend = getResources().getConfiguration().orientation
                == android.content.res.Configuration.ORIENTATION_LANDSCAPE;
        final float fontScale = getResources().getConfiguration().fontScale;
        final boolean krap = krap(getResources().getConfiguration());
        LinearLayout col = new SwipeColumn();
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER_HORIZONTAL);
        col.setPadding(px(12), px(12), px(12), px(4));
        root.addView(col, new FrameLayout.LayoutParams(-1, -1));

        // Meetpunt en status (tik: meetpunt kiezen)
        tvStation = text(20, Theme.STN, Typeface.NORMAL);
        tvStation.setGravity(Gravity.CENTER);
        naamRegels();
        tvStation.setEllipsize(TextUtils.TruncateAt.END);
        tvStation.setPadding(0, px(8), 0, px(4));
        col.addView(tvStation, new LinearLayout.LayoutParams(-1, -2));
        tvStatus = text(14, Theme.DIM, Typeface.NORMAL);
        tvStatus.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        tvStatus.setGravity(Gravity.CENTER);
        tvStatus.setPadding(0, 0, 0, px(4));
        col.addView(tvStatus, new LinearLayout.LayoutParams(-1, -2));
        View.OnClickListener pick = new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                pickStation();
            }
        };
        // Tik op de naam: is die afgekapt, dan schuift hij één keer door om de rest te tonen;
        // anders (en bij lang drukken of tik op de statusregel) meetpunt kiezen
        tvStation.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                if (!scrollNameOnce()) pickStation();
            }
        });
        tvStation.setOnLongClickListener(new View.OnLongClickListener() {
            @Override
            public boolean onLongClick(View v) {
                pickStation();
                return true;
            }
        });
        tvStatus.setOnClickListener(pick);

        // Maan, groot getal, eenheid en trend
        LinearLayout big = new LinearLayout(this);
        big.setOrientation(LinearLayout.HORIZONTAL);
        big.setGravity(Gravity.CENTER);
        // Vaste minimale hoogte: een trendtekst van drie regels ("verwacht" + dag + tijd) mag de
        // rij niet hoger maken, anders springt de grafiek op en neer bij het schuiven
        big.setMinimumHeight(px(4 + 4 * 24));
        col.addView(big, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout moonCol = new LinearLayout(this);
        moonCol.setOrientation(LinearLayout.VERTICAL);
        moonCol.setGravity(Gravity.CENTER_HORIZONTAL);
        moonCol.setPadding(px(4), px(8), px(4), px(8));
        moon = new MoonView(this);
        moonCol.addView(moon, new LinearLayout.LayoutParams(px(34), px(34)));
        tvMoon = text(13, Theme.DIM, Typeface.NORMAL);
        tvMoon.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        tvMoon.setGravity(Gravity.CENTER);
        tvMoon.setPadding(0, px(4), 0, 0);
        moonCol.addView(tvMoon, new LinearLayout.LayoutParams(-2, -2));
        moonCol.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                openMoon();
            }
        });
        LinearLayout.LayoutParams mlp = new LinearLayout.LayoutParams(px(76), -2);
        big.addView(moonCol, mlp);

        tvNum = text(numberSize(), Theme.TEXT, Typeface.BOLD);
        tvNum.setTypeface(Typeface.create("sans-serif-black", Typeface.NORMAL));
        tvNum.setLetterSpacing(-0.03f);
        tvNum.setPadding(px(4), 0, px(12), 0);
        tvNum.setGravity(Gravity.CENTER_VERTICAL);
        big.addView(tvNum, new LinearLayout.LayoutParams(-2, -2));
        big.addOnLayoutChangeListener(new View.OnLayoutChangeListener() {
            @Override
            public void onLayoutChange(View v, int l, int t, int r, int b, int ol, int ot, int or, int ob) {
                // Breedte bekend of gewijzigd: past het getal?
                if (r - l != or - ol) v.post(new Runnable() { public void run() { fitNumber(); } });
            }
        });

        LinearLayout unit = new LinearLayout(this);
        unit.setOrientation(LinearLayout.VERTICAL);
        tvUnit = text(17, Theme.STN, Typeface.NORMAL);
        tvUnit.setText(unitShown());
        unit.addView(tvUnit);
        tvTrend = text(17, Theme.UP, Typeface.NORMAL);
        tvTrend.setPadding(0, px(4), 0, 0);
        tvTrend.setMaxLines(3);
        unit.addView(tvTrend);
        // TalkBack leest getal, eenheid en trend als één zin bij het getal (zie renderA11y)
        unit.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
        // Met grote letters breder, anders komt "cm/u" op een tweede regel (het getal krimpt zo nodig mee)
        big.addView(unit, new LinearLayout.LayoutParams(px(Math.round(84 * Math.max(1f, Math.min(fontScale, MAX_HOOFD)))), -2));
        tvNum.setAccessibilityDelegate(stationActions);
        tvStation.setAccessibilityDelegate(stationActions);

        // Legenda met de waarden van nu
        legend = new LinearLayout(this);
        legend.setOrientation(LinearLayout.HORIZONTAL);
        legend.setGravity(Gravity.CENTER);
        legend.setPadding(0, px(6), 0, px(6));
        // Vaste hoogte, ook als er niets in staat (bijv. Antwerpen: geen astronomisch getij),
        // anders springt de grafiek op en neer bij het schuiven
        legend.setMinimumHeight(px(6 + 6 + 20));
        // Krap (liggend, grote letters): opzet op een tweede regel, anders kwam "opzet −9" letter
        // voor letter onder elkaar
        LinearLayout legendRow = legend;
        if (krap) {
            legend.setOrientation(LinearLayout.VERTICAL);
            legendRow = new LinearLayout(this);
            legendRow.setOrientation(LinearLayout.HORIZONTAL);
            legendRow.setGravity(Gravity.CENTER);
            legend.addView(legendRow, new LinearLayout.LayoutParams(-2, -2));
        }
        swFcst = swatch(Theme.FCST, Theme.DUN);
        legendRow.addView(swFcst, new LinearLayout.LayoutParams(px(25), px(4)));
        tvFcst = legendText(Theme.LEG);
        legendRow.addView(tvFcst);
        swAstro = swatch(Theme.ASTRO, Theme.STIPPELS);
        legendRow.addView(swAstro, new LinearLayout.LayoutParams(px(18), px(4)));
        tvAstro = legendText(Theme.LEG);
        legendRow.addView(tvAstro);
        tvOpzet = legendText(Theme.STN);
        if (krap) {
            tvOpzet.setPadding(px(6), px(2), px(6), 0);
            legend.addView(tvOpzet, new LinearLayout.LayoutParams(-2, -2));
        } else {
            legendRow.addView(tvOpzet);
        }
        col.addView(legend, new LinearLayout.LayoutParams(-1, -2));
        legend.addOnLayoutChangeListener(new View.OnLayoutChangeListener() {
            @Override
            public void onLayoutChange(View v, int l, int t, int r, int b, int ol, int ot, int or, int ob) {
                if (r - l != or - ol) v.post(new Runnable() { public void run() { fitLegend(); } });
            }
        });
        tvNote = text(13, Theme.DIM, Typeface.NORMAL);
        tvNote.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        tvNote.setGravity(Gravity.CENTER);
        tvNote.setVisibility(View.GONE);
        col.addView(tvNote, new LinearLayout.LayoutParams(-1, -2));
        // Echte waterdiepte (ALAT aan en kaartdiepte ingevuld) op een eigen regel onder de legenda
        tvDepth = text(15, Theme.MEAS, Typeface.BOLD);
        tvDepth.setGravity(Gravity.CENTER);
        tvDepth.setPadding(0, 0, 0, px(4));
        tvDepth.setVisibility(View.GONE);
        col.addView(tvDepth, new LinearLayout.LayoutParams(-1, -2));

        // Grafiek: knijpen/slepen/dubbeltik regelt ChartView zelf; tik = vaste zoomstand, lang = instellingen
        chart = new ChartView(this);
        chart.setListener(new ChartView.Listener() {
            @Override
            public void onLongPress() {
                openSettings();
            }

            @Override
            public void onViewChanged() {
                if (tvNum != null) renderValue();
            }
        });
        LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(-1, 0, 1f);
        clp.topMargin = px(4);
        col.addView(chart, clp);

        // Hoog- en laagwater
        tvExt = text(17, Theme.LEG, Typeface.NORMAL);
        tvExt.setGravity(Gravity.CENTER);
        tvExt.setPadding(0, px(8), 0, px(2));
        tvExt.addOnLayoutChangeListener(new View.OnLayoutChangeListener() {
            @Override
            public void onLayoutChange(View v, int l, int t, int r, int b, int ol, int ot, int or, int ob) {
                // Breedte bekend of gewijzigd: regels opnieuw verdelen
                if (r - l != or - ol) v.post(new Runnable() { public void run() { renderTides(); } });
            }
        });
        col.addView(tvExt, new LinearLayout.LayoutParams(-1, -2));
        tvAgger = text(14, Theme.DIM, Typeface.NORMAL);
        tvAgger.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        tvAgger.setGravity(Gravity.CENTER);
        col.addView(tvAgger, new LinearLayout.LayoutParams(-1, -2));
        // Watertemperatuur en afvoer (tik: details)
        tvExtra = text(15, Theme.LEG, Typeface.NORMAL);
        tvExtra.setGravity(Gravity.CENTER);
        tvExtra.setSingleLine(false);
        tvExtra.setMaxLines(5);  // temperatuur, wind, Rijn en Maas elk op een regel als het moet
        tvExtra.setEllipsize(TextUtils.TruncateAt.END);
        tvExtra.addOnLayoutChangeListener(new View.OnLayoutChangeListener() {
            @Override
            public void onLayoutChange(View v, int l, int t, int r, int b, int ol, int ot, int or, int ob) {
                // Breedte bekend of gewijzigd (draaien): regels opnieuw verdelen
                if (r - l != or - ol) v.post(new Runnable() { public void run() { renderExtra(); } });
            }
        });
        tvExtra.setPadding(0, px(6), 0, px(2));
        tvExtra.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                showExtra();
            }
        });
        col.addView(tvExtra, new LinearLayout.LayoutParams(-1, -2));

        // Knoppen onderaan
        LinearLayout buttons = new LinearLayout(this);
        buttons.setGravity(Gravity.CENTER);
        buttons.addView(iconButton(R.drawable.ic_refresh, L.t("Verversen"), new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                if (!fetching) fetch();
            }
        }));
        buttons.addView(iconButton(R.drawable.ic_calendar, L.t("Getijkalender"), new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                openKalender();
            }
        }));
        buttons.addView(iconButton(R.drawable.ic_info, L.t("Informatie"), new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                showInfo(InfoView.HANDLEIDING);
            }
        }));
        buttons.addView(iconButton(R.drawable.ic_settings, L.t("Instellingen"), new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                openSettings();
            }
        }));
        col.addView(buttons, new LinearLayout.LayoutParams(-1, -2));
        if (liggend) {
            // Smalle kolom: de knoppen even breed, anders vielen de buitenste er deels af
            int kolom = Math.round(getResources().getConfiguration().screenWidthDp * (krap ? 0.5f : 0.4f)) - 24;
            for (int i = 0; i < buttons.getChildCount(); i++) {
                View b = buttons.getChildAt(i);
                b.getLayoutParams().width = px(Math.min(64, (kolom - 8) / buttons.getChildCount()));
            }
        }

        // Liggend: gegevens links, grafiek rechts
        if (liggend) {
            col.removeView(chart);
            root.removeView(col);
            col.setGravity(Gravity.CENTER);
            LinearLayout row = new LinearLayout(this);
            row.setOrientation(LinearLayout.HORIZONTAL);
            // De kolom kan scrollen: met grote letters vielen de knoppen onderaan anders van het scherm
            ScrollView sv = new ScrollView(this);
            sv.setFillViewport(true);
            sv.setVerticalScrollBarEnabled(false);
            sv.addView(col, new FrameLayout.LayoutParams(-1, -2));
            row.addView(sv, new LinearLayout.LayoutParams(0, -1, krap ? 5f : 4f));
            LinearLayout.LayoutParams rp = new LinearLayout.LayoutParams(0, -1, krap ? 5f : 6f);
            rp.setMargins(0, px(12), px(8), px(8));
            row.addView(chart, rp);
            root.addView(row, new FrameLayout.LayoutParams(-1, -1));
        }
        tekstFactor = 1f;
        setContentView(root);
        applyNight(getWindow().getDecorView());
    }

    /**
     * Kolom met naam, status en getal: een horizontale veeg over dat bovenste deel (boven de
     * legenda) kiest het volgende (naar links) of vorige meetpunt op afstand.
     */
    private final class SwipeColumn extends LinearLayout {
        private float downX, downY;
        private boolean tracking, swiping;

        SwipeColumn() {
            super(MainActivity.this);
        }

        private boolean inHeader(float y) {
            return legend == null || y < legend.getTop();
        }

        @Override
        public boolean onInterceptTouchEvent(android.view.MotionEvent e) {
            switch (e.getActionMasked()) {
                case android.view.MotionEvent.ACTION_DOWN:
                    downX = e.getX();
                    downY = e.getY();
                    tracking = inHeader(downY);
                    swiping = false;
                    break;
                case android.view.MotionEvent.ACTION_MOVE:
                    if (tracking && !swiping) {
                        float dx = e.getX() - downX, dy = e.getY() - downY;
                        if (Math.abs(dx) > 30 * dp && Math.abs(dy) * 2 < Math.abs(dx)) swiping = true;
                    }
                    break;
                default:
                    break;
            }
            return swiping;
        }

        @Override
        public boolean onTouchEvent(android.view.MotionEvent e) {
            // Hier komen ook aanrakingen die geen kind opving (bijv. op het getal)
            if (e.getActionMasked() == android.view.MotionEvent.ACTION_DOWN) return tracking;
            if (!tracking) return false;
            if (!swiping && e.getActionMasked() == android.view.MotionEvent.ACTION_MOVE) {
                float dx = e.getX() - downX, dy = e.getY() - downY;
                if (Math.abs(dx) > 30 * dp && Math.abs(dy) * 2 < Math.abs(dx)) swiping = true;
            }
            if (e.getActionMasked() == android.view.MotionEvent.ACTION_UP && swiping) {
                float dx = e.getX() - downX, dy = e.getY() - downY;
                if (Math.abs(dx) >= 80 * dp && Math.abs(dy) * 2 < Math.abs(dx)) stationStep(dx < 0 ? 1 : -1);
                swiping = false;
                tracking = false;
            } else if (e.getActionMasked() == android.view.MotionEvent.ACTION_CANCEL
                    || e.getActionMasked() == android.view.MotionEvent.ACTION_UP) {
                swiping = false;
                tracking = false;
            }
            return true;
        }
    }

    /**
     * Volgende (dir = +1, verder weg) of vorige meetpunt in de lijst op afstand. Het gekozen
     * meetpunt staat daarna vast.
     */
    void stationStep(int dir) {
        if (station == null || !hasHome()) {
            showToast(L.t("Locatie onbekend: kies een meetpunt in de lijst"));
            return;
        }
        List<Stations.Station> list = new ArrayList<>();
        for (Stations.Station s : Stations.byDistance(homeLat, homeLon)) {
            if (s.full() || showBare() || s == station) list.add(s);
        }
        int at = list.indexOf(station);
        if (at < 0) return;
        int to = at + dir;
        if (to < 0 || to >= list.size()) {
            showToast(dir > 0 ? L.t("Geen verder meetpunt") : L.t("Dit is het dichtstbijzijnde meetpunt"));
            return;
        }
        Stations.Station next = list.get(to);
        prefs.edit().putString("station", next.code).apply();
        chooseStation();
        render();
        showToast(next.naam);
    }

    @Override
    public void onConfigurationChanged(android.content.res.Configuration c) {
        super.onConfigurationChanged(c);
        moonScreen = null;
        kalenderScreen = null;
        setMoonBack(false);
        buildUi();
        render();
    }

    /** Liggend met grote letters, of een klein toestel: de linkerkolom krijgt dan de helft van het scherm. */
    private static boolean krap(android.content.res.Configuration c) {
        return c.orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE
                && (c.fontScale >= 1.15f || c.screenWidthDp < 680);
    }

    /** Groot getal: 86sp zoals op het ronde scherm, kleiner op lage schermen (liggend). */
    private float numberSize() {
        android.content.res.Configuration c = getResources().getConfiguration();
        boolean liggend = c.orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE;
        float size = Math.max(48, Math.min(86, c.screenHeightDp * (liggend ? 0.2f : 0.13f)));
        if (liggend) {
            // Niet breder dan wat in de linkerkolom naast maan en eenheid overblijft (ongeveer 2,6 keer
            // de lettergrootte voor "+123"); de grootte is in sp en groeit dus mee met Lettergrootte.
            float scale = Math.max(1f, c.fontScale);
            float colDp = c.screenWidthDp * (krap(c) ? 0.5f : 0.4f);
            float room = colDp - 24 - 76 - 84 * Math.min(scale, 1.5f) - 16;
            size = Math.max(30, Math.min(size, room / (2.6f * c.fontScale)));
        }
        return size;
    }

    /**
     * Maakt het grote getal kleiner als het naast maan en eenheid niet past ("+129" op een scherm van
     * 360 dp), anders viel links een stuk van de maantekst weg. De regel houdt zijn hoogte, zodat de
     * grafiek niet verspringt bij het schuiven.
     */
    private void fitNumber() {
        if (tvNum == null) return;
        tvNum.setTextSize(TypedValue.COMPLEX_UNIT_SP, numberSize());
        android.text.TextPaint p = tvNum.getPaint();
        Paint.FontMetricsInt fm = p.getFontMetricsInt();
        tvNum.setMinHeight(fm.descent - fm.ascent);
        LinearLayout row = (LinearLayout) tvNum.getParent();
        int room = row.getWidth() - tvNum.getPaddingLeft() - tvNum.getPaddingRight();
        for (int i = 0; i < row.getChildCount(); i++) {
            View v = row.getChildAt(i);
            if (v != tvNum) room -= v.getLayoutParams().width;  // maan en eenheid: vaste breedte
        }
        if (room <= 0) return;  // nog niet opgemaakt
        float w = p.measureText(tvNum.getText().toString());
        if (w > room) tvNum.setTextSize(TypedValue.COMPLEX_UNIT_PX, p.getTextSize() * (room - 1) / w);
    }

    /**
     * Maakt de legenda zo nodig kleiner, zodat hij op zijn regel past (smal toestel, grote letters),
     * zoals op de iPhone. Anders viel het laatste cijfer van de opzet weg ("−1" in plaats van "−17").
     */
    private void fitLegend() {
        if (legend == null || legend.getWidth() <= 0) return;  // nog niet opgemaakt
        LinearLayout row = (LinearLayout) tvFcst.getParent();
        float vast = 0, tekst = 0;
        for (int i = 0; i < row.getChildCount(); i++) {
            View v = row.getChildAt(i);
            if (v instanceof TextView) ((TextView) v).setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
            if (v.getVisibility() == View.GONE) continue;
            if (v instanceof TextView) {
                vast += v.getPaddingLeft() + v.getPaddingRight() + 1;
                tekst += ((TextView) v).getPaint().measureText(((TextView) v).getText().toString());
            } else {
                vast += v.getLayoutParams().width;
            }
        }
        float ruimte = legend.getWidth() - vast;
        if (tekst <= ruimte || ruimte <= 0) return;
        for (int i = 0; i < row.getChildCount(); i++) {
            if (!(row.getChildAt(i) instanceof TextView)) continue;
            TextView t = (TextView) row.getChildAt(i);
            t.setTextSize(TypedValue.COMPLEX_UNIT_PX, t.getTextSize() * ruimte / tekst);
        }
    }

    private TextView legendText(int color) {
        TextView t = text(15, color, Typeface.NORMAL);
        t.setSingleLine(true);
        t.setPadding(px(6), 0, px(12), 0);
        return t;
    }

    /** Streepje in de legenda, met hetzelfde patroon als de lijn in de grafiek. */
    private View swatch(final int color, final int lijn) {
        return new View(this) {
            final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

            @Override
            protected void onDraw(Canvas c) {
                p.setColor(color);
                float h = getHeight();
                if (lijn == Theme.VOL) {
                    c.drawRect(0, 0, getWidth(), h, p);
                } else if (lijn == Theme.DUN) {
                    c.drawRect(0, h / 4, getWidth(), h * 3 / 4, p);
                } else {
                    float w = getWidth() * 0.22f, stap = (getWidth() - w) / 2;
                    for (int i = 0; i < 3; ++i) c.drawRect(i * stap, 0, i * stap + w, h, p);
                }
            }
        };
    }

    private ImageButton iconButton(int icon, String description, View.OnClickListener l) {
        ImageButton b = new ImageButton(this);
        b.setImageResource(icon);
        b.setColorFilter(Theme.GEAR);
        b.setContentDescription(description);
        GradientDrawable bg = new GradientDrawable();
        bg.setShape(GradientDrawable.OVAL);
        bg.setColor(Color.TRANSPARENT);
        b.setBackground(bg);
        b.setPadding(px(12), px(10), px(12), px(10));
        b.setOnClickListener(l);
        b.setLayoutParams(new LinearLayout.LayoutParams(px(64), px(48)));
        return b;
    }

    // ---- Weergave ---------------------------------------------------------------------------

    private void render() {
        if (station != null) {
            tvStation.setText(station.naam);
        } else {
            tvStation.setText(L.t("Meetpunt kiezen"));
        }
        renderValue();
        chart.setData(shown);
        chart.setWindow(hoursBack, hoursAhead);
        renderWarning();
        renderTides();
        renderExtra();
        renderMoon();
        renderStatus();
        renderA11y();
    }

    /**
     * Groot getal, trend en legenda. Zonder schuiven: de laatste meting met trend. Is de
     * grafiek verschoven of gezoomd, dan de stand op het tijdstip van de cursor (meting,
     * anders verwachting, anders astronomisch) met dat tijdstip, zoals op het 4.3B-scherm.
     */
    private void renderValue() {
        int last = shown.lastSlot();
        int cursor = chart != null && shown.valid ? chart.cursorSlot() : -1;
        int raw = WaterData.NO_VALUE;  // waarde achter het grote getal in cm NAP (voor de waterdiepte)
        tvNum.setTextColor(Theme.TEXT);
        if (cursor >= 0) {
            // In het verleden altijd de gemeten waarde (niet wat er destijds verwacht werd)
            int src = WaterData.METING;
            int v = shown.measuredAt(cursor);
            if (v == WaterData.NO_VALUE) v = shown.valueAt(src = WaterData.VERWACHTING, cursor);
            if (v == WaterData.NO_VALUE) v = shown.valueAt(src = WaterData.ASTRONOMISCH, cursor);
            String t = cursorLabel(cursor);
            if (v == WaterData.NO_VALUE) {
                tvNum.setText(Format.MINUS);
                tvTrend.setText(L.t("geen data {0}", t));
                tvTrend.setTextColor(Theme.DIM);
            } else {
                tvNum.setText(Format.signed(display(v)));
                raw = v;
                String what = src == WaterData.METING ? L.t("gemeten") : src == WaterData.VERWACHTING ? L.t("verwacht") : L.t("astro");
                int col = src == WaterData.METING ? Theme.MEAS : src == WaterData.VERWACHTING ? Theme.FCST : Theme.LEG;
                tvTrend.setText(what + " " + t);
                tvTrend.setTextColor(col);
                tvNum.setTextColor(col);  // getal in de kleur van de lijn
            }
        } else if (!shown.valid || last < 0) {
            tvNum.setText(Format.MINUS);
            tvTrend.setText("");
        } else {
            tvNum.setText(Format.signed(display(shown.lastMeasurement)));
            raw = shown.lastMeasurement;
            int rate = shown.ratePerHour();
            if (rate == WaterData.NO_VALUE) {
                tvTrend.setText("");
            } else {
                String arrow = rate > 0 ? "↑" : rate < 0 ? "↓" : "→";
                tvTrend.setText(arrow + " " + L.t("{0} cm/u", Math.abs(rate)));
                tvTrend.setTextColor(rate > 0 ? Theme.UP : rate < 0 ? Theme.DOWN : Theme.STN);
            }
        }
        fitNumber();
        legend.setVisibility(shown.valid ? View.VISIBLE : View.INVISIBLE);
        // Alle getallen in de legenda horen bij hetzelfde moment als het grote getal (de laatste meting)
        int at = cursor >= 0 ? cursor : last >= 0 ? last : WaterData.NOW_SLOT;
        // Cursor in het gemeten verleden: daar telt de meting, niet wat er destijds verwacht
        // werd, dus geen "Verwacht" in de legenda (wel astro en opzet)
        boolean pastCursor = cursor >= 0 && shown.isMeasuredPast(cursor)
                && shown.measuredAt(cursor) != WaterData.NO_VALUE;
        int f = shown.valueAt(WaterData.VERWACHTING, at);
        int a = shown.valueAt(WaterData.ASTRONOMISCH, at);
        tvFcst.setText(L.t("Verwacht") + " " + (f != WaterData.NO_VALUE ? Format.signed(display(f)) : "?"));
        tvAstro.setText(L.t("Astro") + " " + (a != WaterData.NO_VALUE ? Format.signed(display(a)) : "?"));
        String depth = shown.valid ? depthText(raw) : null;
        tvDepth.setText(depth != null ? depth : "");
        tvDepth.setVisibility(depth != null ? View.VISIBLE : View.GONE);
        // Reeksen die Rijkswaterstaat voor dit meetpunt niet levert, niet in de legenda
        boolean hasF = shown.hasSeries(WaterData.VERWACHTING), hasA = shown.hasSeries(WaterData.ASTRONOMISCH);
        // Cursor waar nog geen meting is: het grote getal is dan al de verwachting, dus niet nog
        // eens "Verwacht" met dezelfde waarde in de legenda
        boolean numberIsForecast = cursor >= 0 && !pastCursor && shown.measuredAt(cursor) == WaterData.NO_VALUE
                && f != WaterData.NO_VALUE;
        boolean showF = hasF && !numberIsForecast && !pastCursor;
        swFcst.setVisibility(showF ? View.VISIBLE : View.GONE);
        tvFcst.setVisibility(showF ? View.VISIBLE : View.GONE);
        swAstro.setVisibility(hasA ? View.VISIBLE : View.GONE);
        tvAstro.setVisibility(hasA ? View.VISIBLE : View.GONE);
        if (shown.valid && shown.astroFrom != null && station != null) {
            tvNote.setText(L.t("astronomisch getij van {0} ({1} km)", shown.astroFrom.naam,
                    Format.km(Stations.distanceKm(station.lat, station.lon, shown.astroFrom))));
            tvNote.setVisibility(View.VISIBLE);
        } else if (shown.valid && station != null && (!shown.hasSeries(WaterData.METING)
                || (!hasF && station.has(Stations.V)) || (!hasA && station.has(Stations.T)))) {
            StringBuilder sb = new StringBuilder();
            if (!shown.hasSeries(WaterData.METING)) sb.append(L.t("geen metingen"));
            if (!hasF) sb.append(sb.length() > 0 ? ", " : "").append(L.t("geen verwachting"));
            if (!hasA) sb.append(sb.length() > 0 ? ", " : "").append(L.t("geen astronomisch getij"));
            tvNote.setText(L.t("{0} van {1} voor dit meetpunt", sb, bron(station)));
            tvNote.setVisibility(View.VISIBLE);
        } else {
            tvNote.setVisibility(View.GONE);
        }
        int mSlot = cursor >= 0 ? cursor : last;
        int m = cursor >= 0 ? shown.measuredAt(cursor) : last >= 0 ? shown.lastMeasurement : WaterData.NO_VALUE;
        int aLast = shown.valueAt(WaterData.ASTRONOMISCH, mSlot);
        tvOpzet.setText(m != WaterData.NO_VALUE && aLast != WaterData.NO_VALUE
                ? L.t("opzet") + " " + Format.signed(m - aLast) : "");
        fitLegend();
        renderA11y();
    }

    // ---- Toegankelijkheid (TalkBack) -------------------------------------------------------

    /** Volgend/vorig meetpunt als TalkBack-acties op de naam en het getal (in plaats van vegen). */
    private final View.AccessibilityDelegate stationActions = new View.AccessibilityDelegate() {
        @Override
        public void onInitializeAccessibilityNodeInfo(View host, AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(host, info);
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(R.id.a11y_next_station, L.t("Volgend meetpunt")));
            info.addAction(new AccessibilityNodeInfo.AccessibilityAction(R.id.a11y_prev_station, L.t("Vorig meetpunt")));
        }

        @Override
        public boolean performAccessibilityAction(View host, int action, Bundle args) {
            if (action == R.id.a11y_next_station || action == R.id.a11y_prev_station) {
                Stations.Station before = station;
                stationStep(action == R.id.a11y_next_station ? 1 : -1);
                if (station != before && station != null) host.announceForAccessibility(station.naam);
                else if (toast != null) host.announceForAccessibility(toast);
                return true;
            }
            return super.performAccessibilityAction(host, action, args);
        }
    };

    /** "stijgt 6 cm per uur", "daalt 4 cm per uur", "gelijk", of null zonder trend. */
    private String trendZin() {
        if (!shown.valid || shown.lastSlot() < 0) return null;
        int rate = shown.ratePerHour();
        if (rate == WaterData.NO_VALUE) return null;
        if (rate > 0) return L.t("stijgt {0} cm per uur", rate);
        if (rate < 0) return L.t("daalt {0} cm per uur", -rate);
        return L.t("gelijk");
    }

    /** Het grote getal als één zin: "Waterstand +85 cm NAP, stijgt 6 cm per uur". */
    private String hoofdZin() {
        if (!shown.valid || shown.lastSlot() < 0 || shown.lastMeasurement == WaterData.NO_VALUE) {
            return L.t("Geen actuele meting");
        }
        String s = L.t("Waterstand {0} {1}", Format.signed(display(shown.lastMeasurement)), unitShown());
        String t = trendZin();
        return t != null ? s + ", " + t : s;
    }

    /** Volgend hoog- en laagwater voluit. */
    private String getijZin() {
        if (!shown.valid) return "";
        WaterData.TideInfo ti = shown.shownTides(Math.max(shown.fetchedAt, nowMs() / 1000L));
        StringBuilder sb = new StringBuilder();
        if (ti.hw.valid) sb.append(L.t("Hoogwater om {0}, {1} cm", dayClock(ti.hw.time), Format.signed(display(ti.hw.value))));
        if (ti.lw.valid) {
            if (sb.length() > 0) sb.append(". ");
            sb.append(L.t("Laagwater om {0}, {1} cm", dayClock(ti.lw.time), Format.signed(display(ti.lw.value))));
        }
        if (sb.length() > 0) {
            sb.append(". ").append(ti.verwacht ? L.t("Volgens de verwachting") : L.t("Volgens het astronomisch getij"));
        }
        return sb.toString();
    }

    /** Alle lijnen op het tijdstip van de cursor: "za 14:20: gemeten +85, astronomisch +80 cm NAP". */
    private String cursorZin(int c) {
        List<String> parts = new ArrayList<>();
        int m = shown.measuredAt(c);
        if (m != WaterData.NO_VALUE) parts.add(L.t("gemeten {0}", Format.signed(display(m))));
        int f = shown.valueAt(WaterData.VERWACHTING, c);
        if (f != WaterData.NO_VALUE && m == WaterData.NO_VALUE) parts.add(L.t("verwacht {0}", Format.signed(display(f))));
        int a = shown.valueAt(WaterData.ASTRONOMISCH, c);
        if (a != WaterData.NO_VALUE) parts.add(L.t("astronomisch {0}", Format.signed(display(a))));
        String what = parts.isEmpty() ? L.t("geen data") : TextUtils.join(", ", parts) + " " + unitShown();
        return cursorLabel(c) + ": " + what;
    }

    /** Wat gehaald wordt (of verwacht), zonder tijd van de meting; null zonder alarm. */
    private String warnZin() {
        if (!warnActive) return null;
        String what = warnLow ? L.t("Verlaagde waterstand")
                : activeClass >= 0 ? Theme.classNames()[activeClass] : L.t("Boven {0}", Format.signed(display(activeLevel)));
        return warn.active ? what : L.t("{0} om {1}", what, dayClock(warn.time));
    }

    /** Teksten voor TalkBack: groot getal, hoog- en laagwater en een samenvatting van de grafiek. */
    private void renderA11y() {
        if (chart == null || tvNum == null || tvExt == null) return;
        int c = shown.valid ? chart.cursorLineSlot() : -1;
        String head = hoofdZin();
        String cur = c >= 0 ? cursorZin(c) : head;
        tvNum.setContentDescription(chart.cursorSlot() >= 0
                ? tvNum.getText() + " " + unitShown() + ", " + tvTrend.getText() : head);
        String tides = getijZin();
        tvExt.setContentDescription(tides.isEmpty() ? null : tides);
        StringBuilder sb = new StringBuilder(L.t("Grafiek van de waterstand"));
        if (!shown.valid) {
            sb.append(". ").append(L.t("Geen gegevens"));
        } else {
            sb.append(". ").append(cur);
            if (!tides.isEmpty()) sb.append(". ").append(tides);
            String w = warnZin();
            if (w != null) sb.append(". ").append(w);
            sb.append(". ").append(chart.windowText());
        }
        chart.setContentDescription(sb.toString());
        chart.setA11yCursorText(cur);
    }

    /** Tijdstip van de cursor, met dag als het niet vandaag is ("za 14:20"). */
    private String cursorLabel(int slot) {
        return dayClock(shown.timeOf(slot));
    }

    /** Tijd, met dag als het niet vandaag is ("za 14:20"). */
    private String dayClock(long t) {
        String clock = Format.clock(t);
        java.util.Calendar a = java.util.Calendar.getInstance(), b = java.util.Calendar.getInstance();
        a.setTimeInMillis(t * 1000L);
        b.setTimeInMillis(nowMs());
        if (a.get(java.util.Calendar.DAY_OF_YEAR) == b.get(java.util.Calendar.DAY_OF_YEAR)) return clock;
        return Format.days()[a.get(java.util.Calendar.DAY_OF_WEEK) - 1] + " " + clock;
    }

    // ---- Grenzen en alarm ------------------------------------------------------------------
    // warnMode: -1 = grenzen van Rijkswaterstaat, 0 = uit, anders een eigen niveau (cm NAP).

    static final int WARN_OFF = 0, WARN_RWS = -1, CUSTOM_MIN = -500, CUSTOM_MAX = 6000;
    private static String[] levelNames() {
        return new String[] {L.t("licht verhoogd"), L.t("verhoogd"), L.t("hoogwater"), L.t("extreem")};
    }

    static boolean isCustom(int mode) {
        return mode != WARN_OFF && mode != WARN_RWS;
    }

    /** Vijf grenzen van Rijkswaterstaat voor het huidige meetpunt, of null. */
    private int[] rwsLevels() {
        return station != null ? Grenzen.of(station.code) : null;
    }

    // Gehaalde grens (hoogste klasse die meting of verwachting haalt, anders de ondergrens)
    private boolean warnActive, warnLow;
    private int activeLevel, activeClass = -1;
    private WaterData.Exceedance warn = new WaterData.Exceedance();

    private void renderWarning() {
        warnActive = false;
        warnLow = false;
        activeLevel = 0;
        activeClass = -1;
        warn = new WaterData.Exceedance();
        int[] g = rwsLevels();
        if (shown.valid && isCustom(warnMode)) {
            WaterData.Exceedance e = shown.checkLevel(warnMode);
            if (e.active || e.expected) {
                warn = e;
                activeLevel = warnMode;
                warnActive = true;
            }
        } else if (shown.valid && warnMode == WARN_RWS && g != null) {
            for (int k = 3; k >= 0 && !warnActive; --k) {
                int level = g[k + 1];
                if (level == Grenzen.NONE) continue;
                WaterData.Exceedance e = shown.checkLevel(level);
                if (e.active || e.expected) {
                    warn = e;
                    activeLevel = level;
                    activeClass = k;
                    warnActive = true;
                }
            }
            if (!warnActive && g[0] != Grenzen.NONE) {
                WaterData.Exceedance e = shown.checkBelow(g[0]);
                if (e.active || e.expected) {
                    warn = e;
                    activeLevel = g[0];
                    warnLow = true;
                    warnActive = true;
                }
            }
        }
        // Lijnen: het eigen niveau altijd, de grenzen van Rijkswaterstaat alleen binnen bereik
        List<ChartView.LevelLine> lines = new ArrayList<>();
        if (isCustom(warnMode)) {
            lines.add(new ChartView.LevelLine(warnMode, warnActive ? warnColor() : Theme.WARN, !warnActive,
                    L.t("alarm {0}", Format.signed(display(warnMode))), true));
        } else if (warnMode == WARN_RWS && g != null) {
            for (int k = 0; k < 4; ++k) {
                int lv = g[k + 1];
                if (lv == Grenzen.NONE) continue;
                boolean on = warnActive && !warnLow && activeClass == k;
                lines.add(new ChartView.LevelLine(lv, Theme.CLASS_COLORS[k], !on,
                        levelNames()[k] + " " + Format.signed(display(lv)), false));
            }
            if (g[0] != Grenzen.NONE) {
                lines.add(new ChartView.LevelLine(g[0], Theme.LOW, !(warnActive && warnLow),
                        L.t("verlaagd {0}", Format.signed(display(g[0]))), false));
            }
        }
        chart.setShift(displayShift());
        chart.setLevels(lines, warnActive ? activeLevel : Integer.MIN_VALUE, warnLow, warnColor());
    }

    private int warnColor() {
        return warnLow ? Theme.LOW : activeClass >= 0 ? Theme.CLASS_COLORS[activeClass] : Theme.ERR;
    }

    private void renderTides() {
        if (!shown.valid) {
            tvExt.setText("");
            tvAgger.setVisibility(View.GONE);
            return;
        }
        WaterData.TideInfo ti = shown.shownTides(Math.max(shown.fetchedAt, nowMs() / 1000L));
        SpannableStringBuilder sb = new SpannableStringBuilder();
        if (ti.hw.valid) tide(sb, L.t("HW"), ti.hw);
        int tussen = sb.length();
        if (ti.hw.valid && ti.lw.valid) sb.append("   " + Format.DOT + "   ");
        int naTussen = sb.length();
        if (ti.lw.valid) tide(sb, L.t("LW"), ti.lw);
        if (sb.length() > 0) {
            // Waar HW en LW vandaan komen, in de kleur van die lijn in de grafiek. Op één regel als het
            // past, anders het woord erboven.
            String bron = ti.verwacht ? L.t("verwacht") : L.t("astronomisch");
            SpannableStringBuilder kop = new SpannableStringBuilder(bron);
            kop.setSpan(new ForegroundColorSpan(ti.verwacht ? Theme.FCST : Theme.ASTRO), 0, kop.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
            kop.setSpan(new RelativeSizeSpan(14f / 17f), 0, kop.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
            int avail = tvExt.getWidth() - tvExt.getPaddingLeft() - tvExt.getPaddingRight();
            if (avail <= 0) avail = getResources().getDisplayMetrics().widthPixels - px(32);
            boolean past = Layout.getDesiredWidth(kop, tvExt.getPaint()) + Layout.getDesiredWidth("   ", tvExt.getPaint())
                    + Layout.getDesiredWidth(sb, tvExt.getPaint()) <= avail;
            // Passen HW en LW ook zonder dat woord niet naast elkaar, dan onder elkaar (zonder losse punt)
            if (!past && Layout.getDesiredWidth(sb, tvExt.getPaint()) > avail) sb.replace(tussen, naTussen, naTussen > tussen ? "\n" : "");
            sb.insert(0, past ? "   " : "\n").insert(0, kop);
        }
        tvExt.setText(sb);
        if (ti.agger && ti.lw2.valid) {
            String t = Format.tideClock(ti.lw2.time, nowMs() / 1000L) + " " + Format.signed(display(ti.lw2.value));
            tvAgger.setText(ti.lw2.time > ti.lw.time ? L.t("agger · 2e laagwater {0}", t)
                    : L.t("agger · 1e laagwater was {0}", t));
            tvAgger.setVisibility(View.VISIBLE);
        } else {
            tvAgger.setVisibility(View.GONE);
        }
    }

    private void tide(SpannableStringBuilder sb, String what, WaterData.Tide t) {
        int start = sb.length();
        sb.append(what);
        sb.setSpan(new ForegroundColorSpan(Theme.DIM), start, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        // Harde spaties: soort, tijd en hoogte blijven bij elkaar als de regel te lang is
        sb.append("\u00A0").append(Format.tideClock(t.time, nowMs() / 1000L).replace(' ', '\u00A0'))
                .append("\u00A0").append(Format.signed(display(t.value)));
    }

    private void renderMoon() {
        long now = nowMs() / 1000L;
        double phase = WaterData.moonPhase(now);
        moon.setPhase(phase);
        int sn = springNeapToday(now);
        // "nieuwe maan", "volle maan" of "wassend 34%" / "afnemend 34%"; alleen "0%" zei weinig
        String name = Astro.phaseName(phase);
        long pct = Math.round(WaterData.moonIllumination(phase) * 100);
        String first = name.equals(L.t("Nieuwe maan")) || name.equals(L.t("Volle maan")) ? name.toLowerCase(L.locale())
                : phase < 0.5 ? L.t("wassend {0}%", pct) : L.t("afnemend {0}%", pct);
        // Past de eerste regel niet in de kolom, dan iets kleiner
        tvMoon.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13);
        float room = px(76 - 8);
        float w = tvMoon.getPaint().measureText(first);
        if (w > room) tvMoon.setTextSize(TypedValue.COMPLEX_UNIT_PX, tvMoon.getTextSize() * room / w);
        tvMoon.setText(first + (sn > 0 ? "\n" + L.t("springtij") : sn < 0 ? "\n" + L.t("doodtij") : ""));
        ((View) tvMoon.getParent()).setContentDescription(L.t("Zon en maan, {0}", tvMoon.getText().toString().replace("\n", ", ")));
    }

    /** Springtij/doodtij vandaag volgens de getijkalender: sleutel (meetpunt|datum) en waarde (null = maan). */
    private String snKey;
    private Integer snValue;
    private boolean snLoading;

    /**
     * Springtij (+1), doodtij (-1) of geen van beide (0) vandaag: met getij van het meetpunt alleen op
     * de springtij- of doodtijdag uit de getijkalender (zoals op het maanscherm), anders volgens de
     * maan. De maand van de kalender is klein en blijft daarna op schijf; tijdens het ophalen niets.
     */
    private int springNeapToday(long now) {
        final Stations.Station st = shown != null ? kalenderStation() : null;
        if (st == null) return WaterData.springNeap(now);
        final java.util.Calendar c = java.util.Calendar.getInstance();
        c.setTimeInMillis(now * 1000L);
        final String key = st.code + "|" + c.get(java.util.Calendar.YEAR) + "-" + c.get(java.util.Calendar.DAY_OF_YEAR);
        if (key.equals(snKey) && !snLoading) return snValue != null ? snValue : WaterData.springNeap(now);
        if (!key.equals(snKey)) {
            snKey = key;
            snValue = null;
            snLoading = true;
            final long t = now;
            executor.execute(new Runnable() {
                @Override
                public void run() {
                    Integer v = null;
                    try {
                        GetijKalender.Month mo = GetijKalender.month(st.code, st.has(Stations.M),
                                c.get(java.util.Calendar.YEAR), c.get(java.util.Calendar.MONTH) + 1);
                        if (mo != null && mo.tidal()) {
                            for (GetijKalender.Day d : mo.days) {
                                if (t >= d.start && t < d.end) v = d.spring ? 1 : d.neap ? -1 : 0;
                            }
                        }
                    } catch (Exception e) {
                        v = null;  // offline of fout: dan volgens de maan
                    }
                    final Integer result = v;
                    handler.post(new Runnable() {
                        @Override
                        public void run() {
                            if (!key.equals(snKey)) return;  // intussen ander meetpunt of andere dag
                            snValue = result;
                            snLoading = false;
                            if (tvMoon != null) renderMoon();
                        }
                    });
                }
            });
        }
        return 0;
    }

    private void setStatus(String text, Kind kind) {
        boolean nieuweFout = kind == Kind.ERROR && !text.isEmpty() && (statusKind != kind || !text.equals(statusText));
        statusText = text;
        statusKind = kind;
        renderStatus();
        // Een fout ook laten uitspreken: hij verschijnt zonder dat de focus verandert
        if (nieuweFout && tvStatus != null) tvStatus.announceForAccessibility(text);
    }

    private void renderStatus() {
        long now = nowMs() / 1000L;
        String buf;
        int color = Theme.DIM;
        if (toast != null && nowMs() < toastUntil) {
            buf = toast;
        } else if (statusKind != Kind.INFO || !shown.valid || shown.lastMeasurement == WaterData.NO_VALUE) {
            buf = !statusText.isEmpty() ? statusText : (shown.valid ? L.t("geen actuele meting") : "");
            color = statusKind == Kind.ERROR ? Theme.ERR : statusKind == Kind.WARNING ? Theme.WARN : Theme.DIM;
            // Geen verbinding: ook zeggen hoe oud de getoonde waterstand is, anders lijkt hij van nu
            long oudMin = shown.lastMeasurement == WaterData.NO_VALUE ? 0 : (now - shown.lastMeasurementTime) / 60;
            if (shown.valid && !buf.isEmpty() && oudMin > 25) buf += "\n" + Format.staleData(shown.lastMeasurementTime, oudMin);
        } else {
            // Tijd van de meting (of hoe oud de data is), met daarachter een melding van het alarm
            String t = Format.clock(shown.lastMeasurementTime);
            long ageMin = (now - shown.lastMeasurementTime) / 60;
            String base;
            if (ageMin > 25) {
                base = Format.staleData(shown.lastMeasurementTime, ageMin);
                color = Theme.WARN;
            } else if (warnActive) {
                base = t;
            } else if (station != null && hasHome()) {
                base = t + " " + Format.DOT + " " + Format.km(Stations.distanceKm(homeLat, homeLon, station)) + " km";
            } else {
                base = L.t("gemeten om {0}", t);
            }
            if (warnActive) {
                String what = warnLow ? L.t("Verlaagde waterstand")
                        : activeClass >= 0 ? Theme.classNames()[activeClass] : L.t("Boven {0}", Format.signed(display(activeLevel)));
                buf = base + " " + Format.DOT + " " + (warn.active ? what : L.t("{0} om {1}", what, dayClock(warn.time)));
                if (ageMin <= 25) color = warnColor();
            } else {
                buf = base;
            }
        }
        tvStatus.setText(buf);
        tvStatus.setTextColor(color);
    }

    private void showToast(String text) {
        toast = text;
        toastUntil = nowMs() + 2500;
        renderStatus();
        handler.postDelayed(new Runnable() {
            @Override
            public void run() {
                renderStatus();
            }
        }, 2600);
    }

    // ---- Venster ----------------------------------------------------------------------------

    /** Volgende (dir > 0) of vorige stand uit HOUR_STEPS. */
    static int stepHours(int h, int dir) {
        if (dir > 0) {
            for (int s : HOUR_STEPS) if (s > h) return s;
            return MAX_HOURS;
        }
        for (int i = HOUR_STEPS.length - 1; i >= 0; i--) if (HOUR_STEPS[i] < h) return HOUR_STEPS[i];
        return 1;
    }

    private static int clampHours(int h) {
        return Math.max(1, Math.min(MAX_HOURS, h));
    }

    private void setWindow(int back, int ahead) {
        hoursBack = clampHours(back);
        hoursAhead = clampHours(ahead);
        prefs.edit().putInt("back2", hoursBack).putInt("ahead2", hoursAhead).apply();
        chart.setWindow(hoursBack, hoursAhead);
    }

    // ---- Meetpunt kiezen --------------------------------------------------------------------

    /** Meetpunt kiezen: als lijst of op de kaart, zoals de vorige keer (pref pickerMap, net als iOS). */
    private void pickStation() {
        if (prefs.getBoolean("pickerMap", false)) showMap();
        else pickFromList();
    }

    private void pickFromList() {
        final List<Stations.Station> list = new ArrayList<>();
        for (Stations.Station s : Stations.ALL) {
            if (s.full() || showBare() || s == station) list.add(s);
        }
        // Sorteren op afstand (standaard, als de locatie bekend is) of op naam
        final boolean byName = !hasHome() || prefs.getBoolean("sortByName", false);
        if (byName) {
            final java.text.Collator col = java.text.Collator.getInstance(L.locale());
            col.setStrength(java.text.Collator.PRIMARY);
            java.util.Collections.sort(list, new Comparator<Stations.Station>() {
                @Override
                public int compare(Stations.Station a, Stations.Station b) {
                    return col.compare(sortName(a.naam), sortName(b.naam));
                }
            });
        } else {
            sortByDistance(list);
        }
        final String[] items = new String[list.size() + 1];
        if (hasHome()) {
            Stations.Station n = Stations.nearest(homeLat, homeLon, showBare());
            items[0] = L.t("Automatisch: dichtstbijzijnde ({0})", n.naam);
        } else {
            items[0] = L.t("Automatisch: dichtstbijzijnde (locatie nodig)");
        }
        for (int i = 0; i < list.size(); ++i) {
            Stations.Station s = list.get(i);
            String km = hasHome() ? "  " + Format.DOT + "\u00A0\u00A0" + Format.km(Stations.distanceKm(homeLat, homeLon, s)) + "\u00A0km" : "";  // "· 17 km" niet over twee regels
            String waar = s.isNl() ? "" : "  " + Format.DOT + "  " + Stations.landNaam(s.land)
                    + (s.water != null ? ", " + s.water : "");
            items[i + 1] = s.naam + km + waar + (!s.full() ? "  " + Format.DOT + "  " + L.t("alleen meting")
                    : s.has(Stations.M) ? "  " + Format.DOT + "  " + L.t("op zee, cm MSL") : "");
        }
        AlertDialog.Builder pb = new AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert);
        if (hasHome()) {
            pb.setNeutralButton(byName ? L.t("Op afstand") : L.t("Op naam"), new DialogInterface.OnClickListener() {
                @Override
                public void onClick(DialogInterface d, int which) {
                    prefs.edit().putBoolean("sortByName", !byName).apply();
                    pickFromList();
                }
            });
        }
        pb.setPositiveButton(L.t("Kaart"), new DialogInterface.OnClickListener() {
            @Override
            public void onClick(DialogInterface d, int which) {
                prefs.edit().putBoolean("pickerMap", true).apply();
                showMap();
            }
        });
        // Zoekveld boven de lijst: filtert op naam (en wat er verder in de regel staat), zonder hoofdletters of accenten
        final Context dc = pb.getContext();
        LinearLayout box = new LinearLayout(dc);
        box.setOrientation(LinearLayout.VERTICAL);
        final android.widget.EditText zoek = new android.widget.EditText(dc);
        zoek.setHint(L.t("Zoeken"));
        zoek.setSingleLine(true);
        zoek.setTextColor(Theme.TEXT);
        zoek.setHintTextColor(Theme.DIM);
        zoek.setImeOptions(android.view.inputmethod.EditorInfo.IME_ACTION_SEARCH);
        LinearLayout.LayoutParams zlp = new LinearLayout.LayoutParams(-1, -2);
        zlp.setMargins(px(20), px(4), px(20), 0);
        box.addView(zoek, zlp);
        final ListView lv = new ListView(dc);
        lv.setDivider(null);
        final List<Integer> zichtbaar = new ArrayList<>();
        final List<String> regels = new ArrayList<>();
        final ArrayAdapter<String> ad = new ArrayAdapter<>(dc, android.R.layout.simple_list_item_1, regels);
        lv.setAdapter(ad);
        box.addView(lv, new LinearLayout.LayoutParams(-1, -2));
        final Runnable filter = new Runnable() {
            @Override
            public void run() {
                String q = zoekVorm(zoek.getText().toString().trim());
                zichtbaar.clear();
                regels.clear();
                for (int i = 0; i < items.length; ++i) {
                    if (i > 0 && !q.isEmpty() && !zoekVorm(items[i]).contains(q)) continue;
                    zichtbaar.add(i);
                    regels.add(items[i]);
                }
                if (regels.size() == 1) {  // alleen "Automatisch" over
                    zichtbaar.add(-1);
                    regels.add(L.t("Geen meetpunt gevonden"));
                }
                ad.notifyDataSetChanged();
            }
        };
        filter.run();
        zoek.addTextChangedListener(new android.text.TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence c, int a, int b, int n) {}
            @Override
            public void onTextChanged(CharSequence c, int a, int b, int n) {}
            @Override
            public void afterTextChanged(android.text.Editable e) {
                filter.run();
            }
        });
        pb.setView(box);
        final AlertDialog dlg = Sluitknop.dialoog(pb, this, byName ? L.t("Meetpunt (op naam)") : L.t("Meetpunt (op afstand)"));
        lv.setOnItemClickListener(new android.widget.AdapterView.OnItemClickListener() {
            @Override
            public void onItemClick(android.widget.AdapterView<?> parent, View v, int pos, long id) {
                int which = zichtbaar.get(pos);
                if (which < 0) return;  // "Geen meetpunt gevonden"
                dlg.dismiss();
                if (which == 0) {
                    prefs.edit().putString("station", "").apply();
                    if (!hasLocationPermission()) {
                        requestPermissions(new String[] {Manifest.permission.ACCESS_COARSE_LOCATION}, 1);
                    } else {
                        updateLocation();
                    }
                } else {
                    prefs.edit().putString("station", list.get(which - 1).code).apply();
                }
                chooseStation();
                render();
            }
        });
        showStyled(dlg);
    }

    /** Kleine letters zonder accenten, om te zoeken ("Rüdesheim" vindt ook "rudesheim"). */
    static String zoekVorm(String s) {
        return java.text.Normalizer.normalize(s, java.text.Normalizer.Form.NFD).replaceAll("\\p{M}", "")
                .toLowerCase(java.util.Locale.ROOT);
    }

    /** Kaart met alle meetpunten van de landen die aan staan; tik op een stip om te kiezen. */
    private void showMap() {
        final android.app.Dialog dlg = new android.app.Dialog(this, android.R.style.Theme_Black_NoTitleBar_Fullscreen);
        FrameLayout root = new FrameLayout(this);
        final StationMapView map = new StationMapView(this);
        map.setContentDescription(L.t("Kaart met meetpunten. Met de knop Lijst kies je er een uit een lijst."));
        final List<Stations.Station> list = new ArrayList<>();
        for (Stations.Station s : Stations.ALL) if (s.full() || showBare() || s == station) list.add(s);
        map.setStations(list.toArray(new Stations.Station[0]), station);
        if (station != null) map.center(station.lat, station.lon, 10);
        else if (hasHome()) map.center(homeLat, homeLon, 10);
        else map.center(52.1, 5.3, 7);
        root.addView(map, new FrameLayout.LayoutParams(-1, -1));
        // Kruisje rechtsboven, op een donker rondje zodat het op de kaart goed te zien is
        final FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(px(Sluitknop.MAAT), px(Sluitknop.MAAT), Gravity.TOP | Gravity.END);
        lp.setMargins(0, px(36), px(8), 0);
        View shade = new View(this);
        GradientDrawable dark = new GradientDrawable();
        dark.setShape(GradientDrawable.OVAL);
        dark.setColor(0xDD061018);
        shade.setBackground(new InsetDrawable(dark, px(6)));
        root.addView(shade, lp);
        root.addView(Sluitknop.knop(this, new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                dlg.dismiss();
            }
        }), lp);
        // Linksboven: terug naar de lijst (wordt onthouden, net als de kaart)
        TextView lijst = new TextView(this);
        lijst.setText("\u2630  " + L.t("Lijst"));
        lijst.setContentDescription(L.t("Lijst"));
        lijst.setTextColor(0xFFFFFFFF);
        lijst.setTextSize(15);
        lijst.setGravity(Gravity.CENTER);
        lijst.setPadding(px(14), 0, px(14), 0);
        GradientDrawable pill = new GradientDrawable();
        pill.setCornerRadius(px(20));
        pill.setColor(0xDD061018);
        lijst.setBackground(pill);
        final FrameLayout.LayoutParams tlp = new FrameLayout.LayoutParams(-2, px(Sluitknop.MAAT) - px(8), Gravity.TOP | Gravity.START);
        tlp.setMargins(px(12), px(40), 0, 0);
        root.addView(lijst, tlp);
        lijst.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                prefs.edit().putBoolean("pickerMap", false).apply();
                dlg.dismiss();
                pickFromList();
            }
        });
        // Rechtsonder: terug naar automatisch, het meetpunt het dichtst bij je locatie
        final boolean autoNu = autoStation();
        View locate = new View(this) {
            private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
            private final android.graphics.Path arrow = new android.graphics.Path();

            @Override
            protected void onDraw(Canvas c) {
                float w = getWidth(), h = getHeight(), r = Math.min(w, h) / 2f;
                p.setStyle(Paint.Style.FILL);
                p.setColor(0xF20C1C28);
                c.drawCircle(w / 2, h / 2, r - px(1), p);
                p.setStyle(Paint.Style.STROKE);
                p.setStrokeWidth(px(1));
                p.setColor(0x26FFFFFF);
                c.drawCircle(w / 2, h / 2, r - px(1), p);
                // Pijltje zoals bij kaart-apps: naar rechtsboven
                float a = r * 0.42f;
                arrow.reset();
                arrow.moveTo(w / 2 + a, h / 2 - a);
                arrow.lineTo(w / 2 - a, h / 2 - a * 0.05f);
                arrow.lineTo(w / 2 - a * 0.05f, h / 2 + a * 0.05f);
                arrow.lineTo(w / 2 + a * 0.05f, h / 2 + a);
                arrow.close();
                p.setColor(Theme.MEAS);
                p.setStrokeJoin(Paint.Join.ROUND);
                p.setStrokeWidth(px(2));
                p.setStyle(autoNu ? Paint.Style.FILL_AND_STROKE : Paint.Style.STROKE);
                c.drawPath(arrow, p);
            }
        };
        locate.setContentDescription(L.t("Automatisch: dichtstbijzijnde meetpunt"));
        final FrameLayout.LayoutParams llp = new FrameLayout.LayoutParams(px(52), px(52), Gravity.BOTTOM | Gravity.END);
        llp.setMargins(0, 0, px(16), px(40));
        root.addView(locate, llp);
        locate.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                prefs.edit().putString("station", "").apply();
                dlg.dismiss();
                if (!hasLocationPermission()) {
                    requestPermissions(new String[] {Manifest.permission.ACCESS_COARSE_LOCATION}, 1);
                } else {
                    updateLocation();
                }
                chooseStation();
                render();
            }
        });
        map.setListener(new StationMapView.Listener() {
            @Override
            public void onStation(final Stations.Station s) {
                StringBuilder sub = new StringBuilder();
                if (hasHome()) sub.append(Format.km(Stations.distanceKm(homeLat, homeLon, s))).append(" km");
                if (!s.isNl()) {
                    if (sub.length() > 0) sub.append("  ").append(Format.DOT).append("  ");
                    sub.append(Stations.landNaam(s.land));
                    if (s.water != null) sub.append(", ").append(s.water);
                }
                if (!s.full()) sub.append(sub.length() > 0 ? "  " + Format.DOT + "  " : "").append(L.t("alleen meting"));
                else if (s.has(Stations.M)) sub.append(sub.length() > 0 ? "  " + Format.DOT + "  " : "")
                        .append(L.t("op zee, cm t.o.v. gemiddeld zeeniveau"));
                AlertDialog.Builder b = new AlertDialog.Builder(MainActivity.this, android.R.style.Theme_Material_Dialog_Alert)
                        .setMessage(s == station ? (sub.length() > 0 ? sub + "\n\n" : "") + L.t("Dit meetpunt is nu gekozen.") : sub);
                if (s != station) {
                    b.setPositiveButton(L.t("Kies"), new DialogInterface.OnClickListener() {
                        @Override
                        public void onClick(DialogInterface d, int which) {
                            prefs.edit().putString("station", s.code).apply();
                            dlg.dismiss();
                            chooseStation();
                            render();
                        }
                    });
                }
                showStyled(Sluitknop.dialoog(b, MainActivity.this, s.naam));
            }
        });
        // De kaart loopt door achter de systeembalken; knoppen en bronvermelding blijven erbuiten
        root.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() {
            @Override
            @SuppressWarnings("deprecation")
            public WindowInsets onApplyWindowInsets(View v, WindowInsets in) {
                int l = in.getSystemWindowInsetLeft(), t = in.getSystemWindowInsetTop();
                int r = in.getSystemWindowInsetRight(), b = in.getSystemWindowInsetBottom();
                if (android.os.Build.VERSION.SDK_INT >= 28 && in.getDisplayCutout() != null) {
                    l = Math.max(l, in.getDisplayCutout().getSafeInsetLeft());
                    t = Math.max(t, in.getDisplayCutout().getSafeInsetTop());
                    r = Math.max(r, in.getDisplayCutout().getSafeInsetRight());
                    b = Math.max(b, in.getDisplayCutout().getSafeInsetBottom());
                }
                lp.setMargins(0, Math.max(px(36), t + px(4)), r + px(8), 0);
                tlp.setMargins(l + px(12), Math.max(px(40), t + px(8)), 0, 0);
                llp.setMargins(0, 0, r + px(16), b + px(40));
                map.setPadding(l, t, r, b);  // plek van de bronvermelding
                v.requestLayout();
                return in.consumeSystemWindowInsets();
            }
        });
        dlg.setContentView(root);
        dlg.show();
    }

    /** "'s-Hertogenbosch" sorteert onder de H. */
    private static String sortName(String naam) {
        return naam.startsWith("'s-") ? naam.substring(3) : naam;
    }

    private void sortByDistance(List<Stations.Station> list) {
        java.util.Collections.sort(list, new Comparator<Stations.Station>() {
            @Override
            public int compare(Stations.Station a, Stations.Station b) {
                return Double.compare(Stations.distanceKm(homeLat, homeLon, a), Stations.distanceKm(homeLat, homeLon, b));
            }
        });
    }

    // ---- Instellingen -----------------------------------------------------------------------

    /** Alarm kiezen: 0 = uit, 1 = grenzen van Rijkswaterstaat, 2 = eigen niveau. */
    private void setWarnKind(int kind) {
        if (kind == 2 && !isCustom(warnMode) && !prefs.contains("warnCustom") && shown.valid
                && shown.lastMeasurement != WaterData.NO_VALUE) {
            // Eerste keer eigen niveau: iets boven de huidige stand
            customLevel = (int) Math.floor(shown.lastMeasurement / 10.0) * 10 + 50;
            if (customLevel == 0) customLevel = 10;
        }
        setWarnMode(kind == 0 ? WARN_OFF : kind == 1 ? WARN_RWS : customLevel);
    }

    private int warnKind() {
        return warnMode == WARN_OFF ? 0 : warnMode == WARN_RWS ? 1 : 2;
    }

    /** Eigen niveau 10 cm hoger of lager. */
    private void stepCustom(int dir) {
        if (!isCustom(warnMode)) return;
        int lvl = warnMode + dir * 10;
        if (lvl == 0) lvl = dir > 0 ? 10 : -10;  // 0 betekent "uit"
        setWarnMode(Math.max(CUSTOM_MIN, Math.min(CUSTOM_MAX, lvl)));
    }

    private void setWarnMode(int mode) {
        warnMode = mode;
        SharedPreferences.Editor ed = prefs.edit().putInt("warn", mode);
        if (isCustom(mode)) {
            customLevel = mode;
            ed.putInt("warnCustom", mode);
        }
        ed.apply();
        renderWarning();
        renderStatus();
        herplanMeldingen();
    }

    // ---- Melding bij grens (Melding.java) ----------------------------------------------------

    /** Bijwerken van de schakelaar in de instellingen als de toestemming binnenkomt; null = dicht. */
    private Runnable meldingRefresh;

    /** Meldingen opnieuw inplannen voor het getoonde meetpunt (op de achtergrond). */
    private void herplanMeldingen() {
        // Even wachten, zodat het verstellen van de grens in stappen niet bij elke tussenstap meldt
        handler.removeCallbacks(meldingPlan);
        handler.postDelayed(meldingPlan, 2000);
    }

    private final Runnable meldingPlan = new Runnable() {
        @Override
        public void run() {
            if (!shown.valid || station == null) return;
            final WaterData d = shown;
            final Stations.Station st = station;
            final Context app = getApplicationContext();
            Rws.POOL.execute(new Runnable() {
                @Override
                public void run() {
                    Melding.plan(app, d, st);
                }
            });
        }
    };

    /** Schakelaar Melding bij grens: aan vraagt zo nodig eerst de toestemming van Android. */
    private void setMelding(boolean on) {
        if (on && android.os.Build.VERSION.SDK_INT >= 33
                && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[] {Manifest.permission.POST_NOTIFICATIONS}, 2);
            return;
        }
        Melding.zet(this, on);
        if (on && !Melding.toegestaan(this)) showToast(L.t("Meldingen staan uit voor Waterstand in de instellingen van Android"));
        herplanMeldingen();
        if (meldingRefresh != null) meldingRefresh.run();
    }

    private String meldingVoorafLabel() {
        int m = Melding.vooraf(this);
        if (m == 0) return L.t("bij grens");
        if (m < 60) return L.t("{0} min", m);
        return L.t("{0} uur", m / 60);
    }

    private void stepMeldingVooraf(int dir) {
        int[] st = Melding.VOORAF;
        int i = 0;
        for (int k = 0; k < st.length; ++k) if (st[k] == Melding.vooraf(this)) i = k;
        i = Math.max(0, Math.min(st.length - 1, i + dir));
        prefs.edit().putInt(Melding.PREF_VOORAF, st[i]).apply();
        herplanMeldingen();
    }

    private String warnSub() {
        switch (warnKind()) {
            case 1: {
                int[] g = rwsLevels();
                if (g == null) return L.t("Rijkswaterstaat heeft geen grenzen voor dit meetpunt");
                StringBuilder sb = new StringBuilder();
                if (g[0] != Grenzen.NONE) sb.append(L.t("onder {0}", Format.signed(display(g[0]))));
                StringBuilder up = new StringBuilder();
                for (int k = 1; k < 5; ++k) {
                    if (g[k] == Grenzen.NONE) continue;
                    if (up.length() > 0) up.append(" / ");
                    up.append(Format.signed(display(g[k])));
                }
                if (up.length() > 0) sb.append(sb.length() > 0 ? ", " : "").append(L.t("boven {0}", up));
                return L.t("Grenzen van Rijkswaterstaat: {0}", sb);
            }
            case 2:
                return L.t("Eigen grens in {0}, als lijn in de grafiek", unitShown());
            default:
                return L.t("Geen waarschuwing");
        }
    }

    // ---- Hoogte t.o.v. ALAT -------------------------------------------------------------------
    // De gegevens blijven intern in cm NAP; alleen wat op het scherm staat schuift op. Zie AppModel+Alat.swift.

    /** Instelling "Hoogte t.o.v. ALAT". Geldt alleen bij meetpunten met een ALAT-waarde. */
    private boolean alatOn() {
        return prefs.getBoolean("alat", false);
    }

    /** Kaartdiepte in cm onder ALAT, zoals in de zeekaart (negatief = droogvallend); 0 = niet ingevuld. */
    private int chartDepth() {
        return prefs.getInt("chartDepth", 0);
    }

    private void setChartDepth(int cm) {
        prefs.edit().putInt("chartDepth", Math.max(Alat.CHART_DEPTH_MIN, Math.min(Alat.CHART_DEPTH_MAX, cm))).apply();
        renderValue();
    }

    /** NAP boven ALAT bij het huidige meetpunt, of Alat.NONE. */
    private int alatOffset() {
        return Alat.offset(station);
    }

    /** Staat het scherm nu in cm ALAT? */
    private boolean showsAlat() {
        return alatOn() && alatOffset() != Alat.NONE;
    }

    /** Een waarde in cm NAP zoals hij getoond wordt (in cm ALAT als dat aan staat). */
    private int display(int nap) {
        if (nap == WaterData.NO_VALUE || !showsAlat()) return nap;
        return nap + alatOffset();
    }

    /** Wat er bij een getoonde waarde opgeteld is (0 bij NAP). */
    private int displayShift() {
        return showsAlat() ? alatOffset() : 0;
    }

    /** Eenheid naast het grote getal. */
    private String unitShown() {
        if (showsAlat()) return "cm ALAT";
        return station != null ? station.eenheid() : "cm NAP";
    }

    /** "diepte 3,4 m" (of "droog") bij een stand in cm NAP, als ALAT aan staat en er een kaartdiepte is; anders null. */
    private String depthText(int nap) {
        if (!showsAlat() || chartDepth() == 0 || nap == WaterData.NO_VALUE) return null;
        int d = Alat.depth(chartDepth(), display(nap));
        return d <= 0 ? L.t("droog") : L.t("diepte {0}", Alat.meters(d));
    }

    /** Uitleg onder de schakelaar ALAT, met de waarde bij het huidige meetpunt. */
    private String alatText() {
        String uitleg = L.t("ALAT (vroeger LAT) is het laagste astronomische getij: daarop staan de dieptes in de zeekaarten. Alleen bij {0} meetpunten aan getijwater: aan zee, in de Wadden, Zeeland, de Nieuwe Waterweg en op de rivieren tot Dordrecht en Schoonhoven.", Alat.tabel().size());
        if (station == null) return uitleg;
        int o = alatOffset();
        if (o == Alat.NONE) return uitleg + " " + L.t("Bij {0} blijft het {1}.", station.naam, station.eenheid());
        return uitleg + " " + L.t("Bij {0} ligt NAP {1} cm boven ALAT.", station.naam, o);
    }

    // ---- Nachtmodus -------------------------------------------------------------------------

    /** Scherm nu rood en gedimd? Auto volgt het donkere thema van de telefoon. */
    private boolean nightActive() {
        if (nightMode == 1) return true;
        if (nightMode != 2) return false;
        int ui = getResources().getConfiguration().uiMode & android.content.res.Configuration.UI_MODE_NIGHT_MASK;
        return ui == android.content.res.Configuration.UI_MODE_NIGHT_YES;
    }

    /** Rood en gedimd filter (zoals de nachtstand van de ESP32-schermen) op een venster. */
    private void applyNight(View v) {
        if (v == null) return;
        if (nightActive()) {
            android.graphics.ColorMatrix m = new android.graphics.ColorMatrix();
            m.setSaturation(0);
            android.graphics.ColorMatrix red = new android.graphics.ColorMatrix();
            red.setScale(0.8f, 0.1f, 0.06f, 1f);
            m.postConcat(red);
            Paint p = new Paint();
            p.setColorFilter(new android.graphics.ColorMatrixColorFilter(m));
            v.setLayerType(View.LAYER_TYPE_HARDWARE, p);
        } else {
            v.setLayerType(View.LAYER_TYPE_NONE, null);
        }
    }

    private void setNightMode(int mode) {
        nightMode = Math.max(0, Math.min(2, mode));
        prefs.edit().putInt("night", nightMode).apply();
        applyNight(getWindow().getDecorView());
        if (openDialog != null && openDialog.getWindow() != null) applyNight(openDialog.getWindow().getDecorView());
    }

    private AlertDialog openDialog;

    /** Rij met een naam en knoppen naast elkaar (zoals een gesegmenteerde keuze). */
    private TextView[] segmentRow(LinearLayout parent, String name, String[] options) {
        LinearLayout row = new LinearLayout(this);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, px(14), 0, 0);
        TextView label = text(16, Theme.STN, Typeface.NORMAL);
        label.setText(name);
        row.addView(label, new LinearLayout.LayoutParams(0, -2, 1f));
        LinearLayout seg = new LinearLayout(this);
        GradientDrawable sb = new GradientDrawable();
        sb.setColor(Theme.BTN);
        sb.setCornerRadius(px(20));
        seg.setBackground(sb);
        seg.setPadding(px(3), px(3), px(3), px(3));
        TextView[] out = new TextView[options.length];
        for (int i = 0; i < options.length; ++i) {
            TextView t = text(15, Theme.STN, Typeface.NORMAL);
            t.setText(options[i]);
            t.setGravity(Gravity.CENTER);
            t.setPadding(px(14), px(8), px(14), px(8));
            // TalkBack: "Alarm: RWS", anders zegt "Uit" niet waarvan
            t.setContentDescription(name + ": " + options[i]);
            Theme.heleWoorden(t);
            seg.addView(t, new LinearLayout.LayoutParams(-2, -2));
            out[i] = t;
        }
        row.addView(seg);
        parent.addView(row, new LinearLayout.LayoutParams(-1, -2));
        naastElkaar(row, label, seg);
        return out;
    }

    /** Past de naam niet zonder een woord af te breken naast de knoppen, dan komt hij erboven. */
    private static void naastElkaar(final LinearLayout row, final TextView label, final View knoppen) {
        row.addOnLayoutChangeListener(new View.OnLayoutChangeListener() {
            @Override
            public void onLayoutChange(View v, int l, int t, int r, int b, int ol, int ot, int or, int ob) {
                if (r - l == or - ol || r <= l) return;
                float woord = 0;
                for (String w : label.getText().toString().split(" ")) woord = Math.max(woord, label.getPaint().measureText(w));
                int nodig = 0;
                for (int i = 0; i < row.getChildCount(); i++) {
                    View k = row.getChildAt(i);
                    if (k == label) continue;
                    int vast = k.getLayoutParams().width;
                    if (vast < 0) {
                        k.measure(View.MeasureSpec.UNSPECIFIED, View.MeasureSpec.UNSPECIFIED);
                        vast = k.getMeasuredWidth();
                    }
                    nodig += vast;
                }
                final boolean boven = woord + nodig > r - l;
                if (boven == (row.getOrientation() == LinearLayout.VERTICAL)) return;
                row.post(new Runnable() {
                    @Override
                    public void run() {
                        row.setOrientation(boven ? LinearLayout.VERTICAL : LinearLayout.HORIZONTAL);
                        row.setGravity(boven ? Gravity.START : Gravity.CENTER_VERTICAL);
                        label.setLayoutParams(boven ? new LinearLayout.LayoutParams(-1, -2) : new LinearLayout.LayoutParams(0, -2, 1f));
                        ((LinearLayout.LayoutParams) knoppen.getLayoutParams()).topMargin = boven ? Math.round(row.getResources().getDisplayMetrics().density * 8) : 0;
                        row.requestLayout();
                    }
                });
            }
        });
    }

    private void selectSegment(TextView[] seg, int selected) {
        for (int i = 0; i < seg.length; ++i) {
            seg[i].setSelected(i == selected);
            if (i == selected) {
                GradientDrawable d = new GradientDrawable();
                d.setColor(Theme.DONE);
                Theme.rand(d, true, dp);
                d.setCornerRadius(px(17));
                seg[i].setBackground(d);
                seg[i].setTextColor(Theme.TEXT);
            } else {
                seg[i].setBackground(null);
                seg[i].setTextColor(Theme.STN);
            }
        }
    }

    private void bindSegment(final TextView[] seg, final Step pick, final Runnable refresh) {
        for (int i = 0; i < seg.length; ++i) {
            final int k = i;
            seg[i].setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    pick.step(k);
                    refresh.run();
                }
            });
        }
    }

    private void openSettings() {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setPadding(px(20), px(8), px(20), px(8));

        // Meetpunt
        final TextView stTitle = text(17, Theme.TEXT, Typeface.NORMAL);
        final TextView stSub = text(14, Theme.DIM, Typeface.NORMAL);
        LinearLayout pill = new LinearLayout(this);
        pill.setOrientation(LinearLayout.VERTICAL);
        pill.setGravity(Gravity.CENTER);
        pill.setPadding(px(16), px(10), px(16), px(10));
        GradientDrawable pb = new GradientDrawable();
        pb.setColor(Theme.BTN);
        pb.setCornerRadius(px(24));
        pill.setBackground(pb);
        stTitle.setGravity(Gravity.CENTER);
        stSub.setGravity(Gravity.CENTER);
        stSub.setPadding(0, px(4), 0, 0);
        pill.addView(stTitle, new LinearLayout.LayoutParams(-1, -2));
        pill.addView(stSub, new LinearLayout.LayoutParams(-1, -2));
        box.addView(pill, new LinearLayout.LayoutParams(-1, -2));

        final TextView back = stepper(box, L.t("Uren terug"));
        final TextView ahead = stepper(box, L.t("Uren vooruit"));
        final TextView[] warnSeg = segmentRow(box, L.t("Alarm"), new String[] {L.t("Uit"), L.t("RWS"), L.t("Eigen")});
        final TextView warnVal = stepper(box, L.t("Eigen grens"));
        final View warnRow = (View) warnVal.getParent();
        final TextView warnInfo = text(13, Theme.DIM, Typeface.NORMAL);
        warnInfo.setGravity(Gravity.CENTER);
        warnInfo.setPadding(0, px(6), 0, 0);
        box.addView(warnInfo, new LinearLayout.LayoutParams(-1, -2));

        // Melding bij grens
        final Switch meldSw = new Switch(this);
        meldSw.setText(L.t("Melding bij grens"));
        meldSw.setTextColor(Theme.STN);
        meldSw.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        meldSw.setPadding(0, px(16), 0, px(4));
        box.addView(meldSw, new LinearLayout.LayoutParams(-1, -2));
        final TextView meldInfo = text(13, Theme.DIM, Typeface.NORMAL);
        meldInfo.setText(L.t("Een pushmelding als de meting of de verwachting van Rijkswaterstaat voorbij een grens gaat, ook als de app dicht is. Voor het meetpunt dat de app het laatst toonde."));
        box.addView(meldInfo);
        final TextView meldVal = stepper(box, L.t("Van tevoren"));
        final View meldRow = (View) meldVal.getParent();

        final TextView[] nightSeg = segmentRow(box, L.t("Nachtmodus"), new String[] {L.t("Uit"), L.t("Aan"), L.t("Auto")});
        final TextView nightInfo = text(13, Theme.DIM, Typeface.NORMAL);
        nightInfo.setGravity(Gravity.CENTER);
        nightInfo.setPadding(0, px(6), 0, 0);
        box.addView(nightInfo, new LinearLayout.LayoutParams(-1, -2));

        // Taal: Auto (volgt het toestel) of een vaste taal
        String[] taalOpties = new String[L.CODES.length + 1];
        taalOpties[0] = L.t("Auto");
        for (int i = 0; i < L.CODES.length; i++) taalOpties[i + 1] = L.CODES[i].toUpperCase(java.util.Locale.ROOT);
        final TextView[] taalSeg = segmentRow(box, L.t("Taal"), taalOpties);
        final TextView taalInfo = text(13, Theme.DIM, Typeface.NORMAL);
        taalInfo.setGravity(Gravity.CENTER);
        taalInfo.setPadding(0, px(6), 0, 0);
        box.addView(taalInfo, new LinearLayout.LayoutParams(-1, -2));

        final Switch keepOn = new Switch(this);
        keepOn.setText(L.t("Scherm aan laten"));
        keepOn.setTextColor(Theme.STN);
        keepOn.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        keepOn.setChecked(prefs.getBoolean("keepOn", false));
        keepOn.setPadding(0, px(16), 0, px(4));
        box.addView(keepOn, new LinearLayout.LayoutParams(-1, -2));
        TextView keepInfo = text(13, Theme.DIM, Typeface.NORMAL);
        keepInfo.setText(L.t("Handig als vaste waterstandsklok aan de lader"));
        box.addView(keepInfo);

        // Hoogte t.o.v. ALAT (zeekaart), met kaartdiepte voor de echte waterdiepte
        final Switch alatSw = new Switch(this);
        alatSw.setText(L.t("Hoogte t.o.v. ALAT (zeekaart)"));
        alatSw.setTextColor(Theme.STN);
        alatSw.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        alatSw.setChecked(alatOn());
        alatSw.setPadding(0, px(16), 0, px(4));
        box.addView(alatSw, new LinearLayout.LayoutParams(-1, -2));
        final TextView alatInfo = text(13, Theme.DIM, Typeface.NORMAL);
        box.addView(alatInfo);
        final TextView depthVal = stepper(box, L.t("Kaartdiepte"));
        final View depthRow = (View) depthVal.getParent();
        final TextView depthInfo = text(13, Theme.DIM, Typeface.NORMAL);
        depthInfo.setText(L.t("De diepte uit de zeekaart op jouw locatie (negatief als het droogvalt). Onder de grafiek staat dan de echte waterdiepte: kaartdiepte plus de waterstand boven ALAT."));
        depthInfo.setPadding(0, px(6), 0, 0);
        box.addView(depthInfo);

        final Switch tempSw = new Switch(this);
        tempSw.setText(L.t("Watertemperatuur"));
        tempSw.setTextColor(Theme.STN);
        tempSw.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        tempSw.setChecked(tempOn());
        tempSw.setPadding(0, px(16), 0, px(4));
        box.addView(tempSw, new LinearLayout.LayoutParams(-1, -2));
        TextView tempInfo = text(13, Theme.DIM, Typeface.NORMAL);
        tempInfo.setText(L.t("Onder hoog- en laagwater: de temperatuur van het dichtstbijzijnde meetpunt"));
        box.addView(tempInfo);
        final Switch flowSw = new Switch(this);
        flowSw.setText(L.t("Rivierafvoer"));
        flowSw.setTextColor(Theme.STN);
        flowSw.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        flowSw.setChecked(flowOn());
        flowSw.setPadding(0, px(16), 0, px(4));
        box.addView(flowSw, new LinearLayout.LayoutParams(-1, -2));
        TextView flowInfo = text(13, Theme.DIM, Typeface.NORMAL);
        flowInfo.setText(L.t("Onder hoog- en laagwater: de afvoer van Rijn en Maas"));
        box.addView(flowInfo);
        android.widget.CompoundButton.OnCheckedChangeListener extraListener = new android.widget.CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(android.widget.CompoundButton b, boolean on) {
                prefs.edit().putBoolean(b == tempSw ? "extraTemp" : "extraFlow", on).apply();
                renderExtra();
                if (on) fetchExtra();
            }
        };
        tempSw.setOnCheckedChangeListener(extraListener);
        flowSw.setOnCheckedChangeListener(extraListener);
        final Switch windSw = new Switch(this);
        windSw.setText(L.t("Wind"));
        windSw.setTextColor(Theme.STN);
        windSw.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        windSw.setChecked(windOn());
        windSw.setPadding(0, px(16), 0, px(4));
        box.addView(windSw, new LinearLayout.LayoutParams(-1, -2));
        TextView windInfo = text(13, Theme.DIM, Typeface.NORMAL);
        windInfo.setText(L.t("Onder hoog- en laagwater: windkracht en -richting bij het meetpunt, met stoten (Open-Meteo)"));
        box.addView(windInfo);
        windSw.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(android.widget.CompoundButton b, boolean on) {
                prefs.edit().putBoolean("extraWind", on).apply();
                renderExtra();
                if (on) fetchExtra();
            }
        });

        TextView landen = text(16, Theme.STN, Typeface.BOLD);
        landen.setText(L.t("Landen"));
        landen.setPadding(0, px(20), 0, 0);
        box.addView(landen);
        TextView landenInfo = text(13, Theme.DIM, Typeface.NORMAL);
        landenInfo.setText(L.t("Alleen van landen die aan staan worden meetpunten getoond en gegevens opgehaald."));
        box.addView(landenInfo);
        final String[] landCodes = {Stations.NL, Stations.DE, Stations.BE};
        final Switch[] landSw = new Switch[3];
        for (int i = 0; i < 3; i++) {
            Switch sw = new Switch(this);
            sw.setText(Stations.landNaam(landCodes[i]));
            sw.setTextColor(Theme.STN);
            sw.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
            sw.setChecked(landOn(landCodes[i]));
            sw.setPadding(0, px(10), 0, px(4));
            box.addView(sw, new LinearLayout.LayoutParams(-1, -2));
            TextView info = text(13, Theme.DIM, Typeface.NORMAL);
            info.setText(landText(landCodes[i]));
            box.addView(info);
            landSw[i] = sw;
        }
        for (int i = 0; i < 3; i++) {
            final String land = landCodes[i];
            landSw[i].setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
                @Override
                public void onCheckedChanged(android.widget.CompoundButton b, boolean on) {
                    if (!setLand(land, on)) b.setChecked(true);  // minstens een land aan
                }
            });
        }

        final Switch bare = new Switch(this);
        bare.setText(L.t("Meetpunten met alleen een meting"));
        bare.setTextColor(Theme.STN);
        bare.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        bare.setChecked(showBare());
        bare.setPadding(0, px(16), 0, px(4));
        box.addView(bare, new LinearLayout.LayoutParams(-1, -2));
        int nBare = 0;
        for (Stations.Station s : Stations.ALL) if (!s.full()) nBare++;
        TextView bareInfo = text(13, Theme.DIM, Typeface.NORMAL);
        bareInfo.setText(L.t("{0} extra meetpunten op meren, kanalen en bij sluizen, zonder verwachting of getij", nBare));
        box.addView(bareInfo);

        TextView infoLink = text(15, Theme.MEAS, Typeface.NORMAL);
        infoLink.setText(link(L.t("Informatie: handleiding en uitleg over het getij")));
        infoLink.setPadding(0, px(20), 0, 0);
        box.addView(infoLink);

        TextView about = text(12, Theme.DIM, Typeface.NORMAL);
        about.setText(L.t("Grafiek: tik op een tijdstip of sleep de lijn er met één vinger naartoe, het grote getal loopt mee. Knijp met twee vingers om te zoomen en beweeg ze samen opzij om te schuiven. Dubbeltik of ↺ Nu brengt je terug. Veeg over de naam of het getal voor het volgende of vorige meetpunt. Tik op de maan voor zon en maan."));
        about.setPadding(0, px(16), 0, 0);
        box.addView(about);

        TextView credits = text(12, Theme.DIM, Typeface.NORMAL);
        credits.setText("Waterstand " + versionName() + "\n" + L.t("Gemaakt door {0}, met Claude (Claude Opus 5.5 en 5.6, Anthropic)", MAKER) + "\n"
                + L.t("Vrije software onder de GPL-3.0-licentie") + "\n"
                + REPO_URL.replace("https://", ""));
        credits.setPadding(0, px(12), 0, 0);
        credits.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(REPO_URL)));
                } catch (Exception ignored) {
                }
            }
        });
        box.addView(credits);

        // Bronvermelding: open data van Rijkswaterstaat, met link naar de uitleg van RWS
        TextView source = text(12, Theme.DIM, Typeface.NORMAL);
        source.setText(L.t("Bron: Rijkswaterstaat. Metingen, verwachtingen, astronomisch getij en meetpunten komen uit de Waterwebservices en de alarmgrenzen uit Waterinfo. Rijkswaterstaat stelt deze gegevens beschikbaar als open data. Deze app is niet van Rijkswaterstaat; kijk voor officiële informatie op waterinfo.rws.nl.") + "\n");
        source.append(link(L.t("Over deze gegevens: rijkswaterstaatdata.nl")));
        source.setPadding(0, px(12), 0, px(8));
        source.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(RWS_DATA_URL)));
                } catch (Exception ignored) {
                }
            }
        });
        box.addView(source);
        if (landOn(Stations.DE)) {
            addSourceLink(box, L.t("Duitsland: PEGELONLINE (WSV), licentie DL-DE Zero 2.0"), Pegel.INFO_URL);
            addSourceLink(box, L.t("Duits getij aan de kust: {0}, CC BY 4.0", Bsh.BRON), Bsh.INFO_URL);
        }
        if (landOn(Stations.BE)) addSourceLink(box, L.t("België: {0}", Hic.bron()), Hic.INFO_URL);
        addSourceLink(box, L.t("Wind bij het meetpunt: weerdata door Open-Meteo.com (CC BY 4.0)"), "https://open-meteo.com/");
        final TextView alatSource = text(12, Theme.DIM, Typeface.NORMAL);
        alatSource.setText(link("NAP–ALAT: " + L.t(Alat.BRON)));
        alatSource.setPadding(0, 0, 0, px(8));
        alatSource.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(Alat.INFO_URL)));
                } catch (Exception ignored) {
                }
            }
        });
        box.addView(alatSource);

        final Runnable refresh = new Runnable() {
            @Override
            public void run() {
                stTitle.setText(station != null ? station.naam : L.t("Meetpunt kiezen"));
                stSub.setText(autoStation() ? (hasHome() ? L.t("automatisch, dichtstbij") : L.t("automatisch, locatie onbekend"))
                        : L.t("zelf gekozen · tik om te wijzigen"));
                back.setText(String.valueOf(hoursBack));
                ahead.setText(String.valueOf(hoursAhead));
                selectSegment(warnSeg, warnKind());
                warnVal.setText(Format.signed(display(customLevel)));
                warnRow.setVisibility(warnKind() == 2 ? View.VISIBLE : View.GONE);
                warnInfo.setText(warnSub());
                boolean meldAan = Melding.aan(MainActivity.this) && Melding.toegestaan(MainActivity.this);
                int meldZicht = warnKind() != 0 ? View.VISIBLE : View.GONE;
                meldSw.setVisibility(meldZicht);
                meldInfo.setVisibility(meldZicht);
                if (meldSw.isChecked() != meldAan) {
                    meldSw.setTag("stil");
                    meldSw.setChecked(meldAan);
                    meldSw.setTag(null);
                }
                meldVal.setText(meldingVoorafLabel());
                meldVal.setTextSize(TypedValue.COMPLEX_UNIT_SP, Melding.vooraf(MainActivity.this) == 0 ? 15 : 18);
                meldRow.setVisibility(meldAan && warnKind() != 0 ? View.VISIBLE : View.GONE);
                selectSegment(nightSeg, nightMode);
                alatInfo.setText(alatText());
                boolean depthOn = alatOn() && alatOffset() != Alat.NONE;
                depthVal.setText(chartDepth() == 0 ? L.t("uit") : Alat.meters(chartDepth()));
                depthVal.setTextSize(TypedValue.COMPLEX_UNIT_SP, chartDepth() == 0 ? 18 : 16);
                depthRow.setVisibility(depthOn ? View.VISIBLE : View.GONE);
                depthInfo.setVisibility(depthOn ? View.VISIBLE : View.GONE);
                alatSource.setVisibility(alatOn() ? View.VISIBLE : View.GONE);
                nightInfo.setText(nightMode == 1 ? L.t("Altijd rood en gedimd")
                        : nightMode == 2 ? L.t("Rood en gedimd als je telefoon op donker staat") : L.t("Gewone kleuren"));
                int taal = L.index(Taal.pref(MainActivity.this)) + 1;
                selectSegment(taalSeg, taal);
                taalInfo.setText(taal == 0 ? L.t("Volgt de taal van je telefoon ({0})", L.naam(L.toestel(Taal.toestelTalen())))
                        : L.naam(L.huidig));
            }
        };
        refresh.run();

        bindStepper(back, new Step() {
            @Override
            public void step(int dir) {
                setWindow(stepHours(hoursBack, dir), hoursAhead);
            }
        }, refresh);
        bindStepper(ahead, new Step() {
            @Override
            public void step(int dir) {
                setWindow(hoursBack, stepHours(hoursAhead, dir));
            }
        }, refresh);
        bindSegment(warnSeg, new Step() {
            @Override
            public void step(int k) {
                setWarnKind(k);
            }
        }, refresh);
        bindStepper(warnVal, new Step() {
            @Override
            public void step(int dir) {
                stepCustom(dir);
            }
        }, refresh);
        meldingRefresh = refresh;
        meldSw.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(android.widget.CompoundButton b, boolean on) {
                if (b.getTag() != null) return;  // door refresh gezet
                setMelding(on);
                refresh.run();
            }
        });
        bindStepper(meldVal, new Step() {
            @Override
            public void step(int dir) {
                stepMeldingVooraf(dir);
            }
        }, refresh);
        bindStepper(depthVal, new Step() {
            @Override
            public void step(int dir) {
                setChartDepth(chartDepth() + dir * 10);
            }
        }, refresh);
        alatSw.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(android.widget.CompoundButton b, boolean on) {
                prefs.edit().putBoolean("alat", on).apply();
                tvUnit.setText(unitShown());
                render();
                refresh.run();
                // Ook in de widgets
                final android.content.Context app = getApplicationContext();
                new Thread(new Runnable() {
                    @Override
                    public void run() {
                        WaterWidget.refreshAll(app, false, null);
                    }
                }, "widget").start();
            }
        });
        bindSegment(nightSeg, new Step() {
            @Override
            public void step(int k) {
                setNightMode(k);
            }
        }, refresh);

        ScrollView scroll = new ScrollView(this);
        scroll.addView(box);
        final AlertDialog dialog = Sluitknop.dialoog(new AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert)
                .setView(scroll)
                .setNeutralButton(L.t("Over deze versie"), new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface d, int which) {
                        showChangelog();
                    }
                }), this, L.t("Instellingen"));
        infoLink.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                dialog.dismiss();
                showInfo(InfoView.HANDLEIDING);
            }
        });
        pill.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                dialog.dismiss();
                pickStation();
            }
        });
        for (int i = 0; i < taalSeg.length; i++) {
            final String keuze = i == 0 ? "auto" : L.CODES[i - 1];
            taalSeg[i].setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    if (keuze.equals(Taal.pref(MainActivity.this))) return;
                    prefs.edit().putString(L.PREF, keuze).apply();
                    String oud = L.huidig;
                    Taal.pasToe(MainActivity.this);
                    if (oud.equals(L.huidig)) {
                        refresh.run();
                        return;
                    }
                    // Andere taal: alles opnieuw opbouwen, ook de widgets
                    final android.content.Context app = getApplicationContext();
                    new Thread(new Runnable() {
                        @Override
                        public void run() {
                            WaterWidget.refreshAll(app, false, null);
                        }
                    }, "widget").start();
                    dialog.dismiss();
                    reopenSettings = true;
                    recreate();
                }
            });
        }
        bare.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(android.widget.CompoundButton b, boolean on) {
                prefs.edit().putBoolean("bare", on).apply();
                chooseStation();
                refresh.run();
            }
        });
        keepOn.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(android.widget.CompoundButton b, boolean on) {
                prefs.edit().putBoolean("keepOn", on).apply();
                applyKeepScreenOn();
            }
        });
        showStyled(dialog);
    }

    private void addSourceLink(LinearLayout box, String label, final String url) {
        TextView t = text(12, Theme.DIM, Typeface.NORMAL);
        t.setText(link(label));
        t.setPadding(0, 0, 0, px(8));
        t.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
                } catch (Exception ignored) {
                }
            }
        });
        box.addView(t);
    }

    private String landText(String land) {
        if (Stations.BE.equals(land)) {
            return L.t("HIC (Waterbouwkundig Laboratorium): {0} meetpunten met getij aan de kust en langs Zeeschelde, Durme, Nete, Dijle en Zenne, met verwachting en astronomisch getij. Hoogte in cm TAW (Belgisch peil, ongeveer 2,3 m onder NAP).", Hic.STATIONS.length);
        }
        if (Stations.DE.equals(land)) {
            Stations.Station[] de = Pegel.stations();
            if (germanLoading) return L.t("Lijst met Duitse meetpunten ophalen…");
            if (germanError != null && de.length == 0) return germanError;
            int v = 0, a = 0;
            for (Stations.Station s : de) {
                if (s.has(Stations.V)) v++;
                if (s.has(Stations.A)) a++;
            }
            String lijst = de.length > 0 ? L.t("{0} meetpunten, {1} met verwachting (Rijn, Elbe, Oder, Donau en de kust)", de.length, v)
                    : L.t("Meetpunten van de Duitse waterwegen");
            String getij = a > 0 ? L.t("{0} aan de Noordzeekust en langs Elbe, Weser en Ems met astronomisch getij van het BSH (vanaf vandaag 9:00)", a)
                    : L.t("astronomisch getij aan de Noordzeekust van het BSH");
            return L.t("PEGELONLINE: {0}; {1}. Stand op de peilschaal (cm pegel).", lijst, getij);
        }
        int full = 0;
        for (Stations.Station s : Stations.NL_STATIONS) if (s.full()) full++;
        return L.t("Rijkswaterstaat: {0} meetpunten met verwachting, getij of op zee", full);
    }

    /** Informatiepagina: handleiding en uitleg over het getij. */
    private void showInfo(int tab) {
        ScrollView sv = new ScrollView(this);
        sv.addView(new InfoView(this, tab));
        showStyled(Sluitknop.dialoog(new AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert)
                .setView(sv), this, L.t("Informatie")));
    }

    private void showChangelog() {
        TextView t = text(14, Theme.STN, Typeface.NORMAL);
        t.setText(Changelog.text());
        t.setPadding(px(24), px(8), px(24), px(8));
        ScrollView sv = new ScrollView(this);
        sv.addView(t);
        showStyled(Sluitknop.dialoog(new AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert)
                .setView(sv), this, L.t("Over deze versie"), new Runnable() {
                    @Override
                    public void run() {
                        openSettings();
                    }
                }));
    }

    /** Dialoog in de kleuren van de app: donkerblauw vlak met ronde hoeken, blauwe knoppen. */
    private void showStyled(AlertDialog d) {
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(0xFF0C1C28);
        bg.setCornerRadius(px(20));
        d.getWindow().setBackgroundDrawable(new android.graphics.drawable.InsetDrawable(bg, px(16), px(24), px(16), px(24)));
        d.show();
        openDialog = d;
        applyNight(d.getWindow().getDecorView());
        for (int which : new int[] {AlertDialog.BUTTON_POSITIVE, AlertDialog.BUTTON_NEGATIVE, AlertDialog.BUTTON_NEUTRAL}) {
            Button b = d.getButton(which);
            if (b != null) b.setTextColor(Theme.MEAS);
        }
        if (d.getListView() != null) d.getListView().setDivider(null);
    }

    private interface Step {
        void step(int dir);
    }

    /** Rij "naam  [−]  waarde  [+]"; geeft het waardeveld terug (met de knoppen als tag). */
    private TextView stepper(LinearLayout parent, String name) {
        LinearLayout row = new LinearLayout(this);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, px(14), 0, 0);
        TextView label = text(16, Theme.STN, Typeface.NORMAL);
        label.setText(name);
        row.addView(label, new LinearLayout.LayoutParams(0, -2, 1f));
        Theme.heleWoorden(label);
        Button minus = roundButton(Format.MINUS);
        minus.setContentDescription(L.t("{0}: minder", name));
        TextView val = text(22, Theme.TEXT, Typeface.BOLD);
        val.setGravity(Gravity.CENTER);
        Button plus = roundButton("+");
        plus.setContentDescription(L.t("{0}: meer", name));
        row.addView(minus);
        row.addView(val, new LinearLayout.LayoutParams(px(72), -2));
        row.addView(plus);
        val.setTag(new Button[] {minus, plus});
        parent.addView(row, new LinearLayout.LayoutParams(-1, -2));
        return val;
    }

    private void bindStepper(TextView val, final Step step, final Runnable refresh) {
        Button[] b = (Button[]) val.getTag();
        b[0].setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                step.step(-1);
                refresh.run();
            }
        });
        b[1].setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                step.step(1);
                refresh.run();
            }
        });
    }

    private Button roundButton(String label) {
        Button b = new Button(this);
        b.setText(label);
        b.setTextColor(Theme.TEXT);
        b.setTextSize(TypedValue.COMPLEX_UNIT_SP, 22);
        b.setPadding(0, 0, 0, 0);
        b.setMinWidth(0);
        b.setMinHeight(0);
        b.setMinimumWidth(0);
        b.setMinimumHeight(0);
        b.setStateListAnimator(null);
        GradientDrawable bg = new GradientDrawable();
        bg.setShape(GradientDrawable.OVAL);
        bg.setColor(Theme.BTN);
        b.setBackground(bg);
        b.setLayoutParams(new LinearLayout.LayoutParams(px(48), px(48)));
        return b;
    }

    private void applyKeepScreenOn() {
        if (prefs.getBoolean("keepOn", false)) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    }

    // ---- Zon en maan ------------------------------------------------------------------------

    private void openMoon() {
        if (moonScreen != null) return;
        long now = nowMs() / 1000L;
        double phase = WaterData.moonPhase(now);
        double lat = hasHome() ? homeLat : station != null ? station.lat : 52.0;
        double lon = hasHome() ? homeLon : station != null ? station.lon : 4.3;
        TimeZone tz = TimeZone.getDefault();

        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER);
        col.setBackgroundColor(Theme.BG);
        col.setPadding(px(16), px(32), px(16), px(16));
        col.setClickable(true);
        col.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                closeMoon();
            }
        });

        TextView title = text(24, Theme.TEXT, Typeface.BOLD);
        title.setText(L.t("Zon en maan"));
        Theme.kop(title);
        title.setPadding(px(36), 0, px(36), px(16));  // naast het kruisje
        col.addView(centered(title), new LinearLayout.LayoutParams(-1, -2));
        col.addView(centered(riseSetRow(L.t("Zon"), Astro.sun(now, lat, lon, tz))), new LinearLayout.LayoutParams(-1, -2));
        col.addView(centered(riseSetRow(L.t("Maan"), Astro.moon(now, lat, lon, tz))), new LinearLayout.LayoutParams(-1, -2));
        TextView tw1 = centered(twilightRow(L.t("Burgerlijke schemering"), Astro.twilight(now, lat, lon, tz, 6)));
        tw1.setPadding(0, px(13), 0, px(3));
        col.addView(tw1, new LinearLayout.LayoutParams(-1, -2));
        col.addView(centered(twilightRow(L.t("Nautische schemering"), Astro.twilight(now, lat, lon, tz, 12))),
                new LinearLayout.LayoutParams(-1, -2));
        TextView twInfo = text(13, Theme.DIM, Typeface.NORMAL);
        twInfo.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        twInfo.setText(L.t("van eerste licht tot donker: zon 6° of 12° onder de horizon"));
        twInfo.setPadding(0, px(2), 0, 0);
        col.addView(centered(twInfo), new LinearLayout.LayoutParams(-1, -2));

        LinearLayout pair = new LinearLayout(this);
        pair.setGravity(Gravity.CENTER);
        pair.setPadding(0, px(28), 0, px(8));
        col.addView(pair, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout left = new LinearLayout(this);
        left.setOrientation(LinearLayout.VERTICAL);
        left.setGravity(Gravity.CENTER_HORIZONTAL);
        MoonView big = new MoonView(this);
        big.setPhase(phase);
        left.addView(big, new LinearLayout.LayoutParams(px(110), px(110)));
        TextView pn = text(17, Theme.TEXT, Typeface.NORMAL);
        pn.setText(Astro.phaseName(phase));
        pn.setPadding(0, px(12), 0, px(2));
        Theme.heleWoorden(pn);
        left.addView(centered(pn));
        TextView pc = text(14, Theme.DIM, Typeface.NORMAL);
        pc.setText(L.t("{0}% verlicht", Math.round(WaterData.moonIllumination(phase) * 100)));
        left.addView(centered(pc));
        pair.addView(left, new LinearLayout.LayoutParams(0, -2, 1f));

        LinearLayout right = new LinearLayout(this);
        right.setOrientation(LinearLayout.VERTICAL);
        right.setGravity(Gravity.CENTER_HORIZONTAL);
        TextView tn = text(13, Theme.DIM, Typeface.NORMAL);
        tn.setText(L.t("nieuw"));
        right.addView(centered(tn));
        TideClockView clock = new TideClockView(this);
        clock.setPhase(phase);
        right.addView(clock, new LinearLayout.LayoutParams(px(140), px(140)));
        TextView tv = text(13, Theme.DIM, Typeface.NORMAL);
        tv.setText(L.t("vol"));
        right.addView(centered(tv));

        int sn = WaterData.springNeap(now);
        final double perDay = 1.0 / WaterData.SYNODIC;
        double toSpring = Math.min(daysUntil(phase, perDay), daysUntil(phase, 0.5 + perDay));
        double toNeap = Math.min(daysUntil(phase, 0.25 + perDay), daysUntil(phase, 0.75 + perDay));
        // Volgens de maan; met het getij van het meetpunt komen kop en "over n dagen" daarna alleen
        // daaruit (zie showTideMonth), zodat ze de getijkalender en de regels onderaan niet tegenspreken
        final int moonColor = sn > 0 ? Theme.MEAS : sn < 0 ? Theme.LEG : Theme.TEXT;
        final String moonKop = sn > 0 ? L.t("Springtij") : sn < 0 ? L.t("Doodtij") : (toSpring < toNeap ? L.t("Naar springtij") : L.t("Naar doodtij"));
        long days = Math.round(sn > 0 ? toNeap : sn < 0 ? toSpring : Math.min(toSpring, toNeap));
        String what = sn > 0 ? L.t("doodtij") : sn < 0 ? L.t("springtij") : (toSpring < toNeap ? L.t("springtij") : L.t("doodtij"));
        final String moonSub = days <= 1 ? L.t("{0} over 1 dag", what) : L.t("{0} over {1} dagen", what, days);
        final TextView st = text(17, moonColor, Typeface.NORMAL);
        st.setText(moonKop);
        st.setPadding(0, px(10), 0, px(2));
        right.addView(centered(st));
        final TextView sd = text(14, Theme.DIM, Typeface.NORMAL);
        sd.setText(moonSub);
        right.addView(centered(sd));
        pair.addView(right, new LinearLayout.LayoutParams(0, -2, 1f));

        // Als blok gecentreerd, de streepjes onder elkaar
        LinearLayout keys = new LinearLayout(this);
        keys.setOrientation(LinearLayout.VERTICAL);
        keys.setPadding(0, px(20), 0, 0);
        LinearLayout key = new LinearLayout(this);
        key.setGravity(Gravity.CENTER_VERTICAL);
        key.addView(swatch(Theme.MEAS, Theme.VOL), new LinearLayout.LayoutParams(px(18), px(4)));
        TextView k1 = legendText(Theme.DIM);
        k1.setText(L.t("springtij (meestal 1 tot 4 dagen na nieuwe en volle maan)"));
        k1.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13);
        k1.setSingleLine(false);
        key.addView(k1);
        keys.addView(key, new LinearLayout.LayoutParams(-2, -2));
        LinearLayout key2 = new LinearLayout(this);
        key2.setGravity(Gravity.CENTER_VERTICAL);
        key2.setPadding(0, px(6), 0, 0);
        key2.addView(swatch(Theme.ASTRO, Theme.STIPPELS), new LinearLayout.LayoutParams(px(18), px(4)));
        TextView k2 = legendText(Theme.DIM);
        k2.setText(L.t("doodtij (meestal 1 tot 4 dagen na een kwartier)"));
        k2.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13);
        k2.setSingleLine(false);
        key2.addView(k2);
        keys.addView(key2, new LinearLayout.LayoutParams(-2, -2));
        LinearLayout.LayoutParams kslp = new LinearLayout.LayoutParams(-2, -2);
        kslp.gravity = Gravity.CENTER_HORIZONTAL;
        col.addView(keys, kslp);

        // Getijverschil bij het meetpunt, een maand vooruit (alleen Nederland: komt van RWS)
        final LinearLayout tideBox = new LinearLayout(this);
        tideBox.setOrientation(LinearLayout.VERTICAL);
        tideBox.setGravity(Gravity.CENTER_HORIZONTAL);
        tideBox.setPadding(0, px(32), 0, 0);
        col.addView(tideBox, new LinearLayout.LayoutParams(-1, -2));
        TextView tt = text(20, Theme.TEXT, Typeface.BOLD);
        tt.setText(L.t("Getijverschil"));
        Theme.kop(tt);
        tt.setPadding(0, 0, 0, px(4));
        tideBox.addView(centered(tt));
        TextView tName = text(14, Theme.DIM, Typeface.NORMAL);
        tName.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        tName.setSingleLine(true);
        tName.setEllipsize(TextUtils.TruncateAt.END);
        // Zelfde meetpunt als de getijkalender, zodat beide dezelfde springtij- en doodtijdag noemen
        final Stations.Station bron = kalenderStation();
        tName.setText(bron != null ? bron.naam : station != null ? station.naam : "");
        tName.setPadding(0, 0, 0, px(12));
        tideBox.addView(centered(tName), new LinearLayout.LayoutParams(-1, -2));
        final TextView tState = text(14, Theme.DIM, Typeface.NORMAL);
        tState.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        tideBox.addView(centered(tState), new LinearLayout.LayoutParams(-1, -2));
        final String astroCode = bron != null ? bron.code : null;
        final boolean astroMsl = bron != null && bron.has(Stations.M);
        if (astroCode == null) {
            tState.setText(KalenderScreen.geenGetij(station));
        } else {
            tState.setText(L.t("astronomisch getij ophalen…"));
            // Tijdens het ophalen nog niets, anders sprong "over 7 dagen" naar "over 10 dagen"
            st.setText(" ");
            sd.setText(" ");
            final View screenRef = col;
            final long t = now;
            final TimeZone tzz = tz;
            executor.execute(new Runnable() {
                @Override
                public void run() {
                    GetijMaand.Info info = null;
                    boolean failed = false;
                    try {
                        info = GetijMaand.load(astroCode, astroMsl, t, tzz);
                    } catch (Exception e) {
                        failed = true;
                    }
                    final GetijMaand.Info g = info;
                    final boolean f = failed;
                    handler.post(new Runnable() {
                        @Override
                        public void run() {
                            if (moonScreen == null || screenRef.getParent() == null) return;  // al gesloten
                            if (f || g == null || !g.tidal()) {
                                // Geen (bruikbaar) getij van het meetpunt: dan toch volgens de maan
                                st.setText(moonKop);
                                st.setTextColor(moonColor);
                                sd.setText(moonSub);
                            }
                            if (f) {
                                tState.setText(L.t("Ophalen bij Rijkswaterstaat lukte niet."));
                                tState.setTextColor(Theme.ERR);
                            } else if (g == null) {
                                tState.setText(L.t("Geen astronomisch getij voor dit meetpunt."));
                            } else {
                                tideBox.removeView(tState);
                                showTideMonth(tideBox, g, st, sd);
                            }
                        }
                    });
                }
            });
        }

        // Naar de getijkalender (zoals op iOS)
        TextView kal = text(17, Theme.MEAS, Typeface.BOLD);
        kal.setText(L.t("Getijkalender"));
        kal.setCompoundDrawablesRelativeWithIntrinsicBounds(R.drawable.ic_calendar, 0, 0, 0);
        kal.setCompoundDrawablePadding(px(8));
        if (kal.getCompoundDrawablesRelative()[0] != null) kal.getCompoundDrawablesRelative()[0].setTint(Theme.MEAS);
        kal.setGravity(Gravity.CENTER);
        kal.setMinHeight(px(44));
        kal.setPadding(px(16), 0, px(16), 0);
        GradientDrawable kb = new GradientDrawable();
        kb.setColor(Theme.BTN);
        kb.setCornerRadius(px(22));
        kal.setBackground(kb);
        kal.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                openKalender();
            }
        });
        LinearLayout.LayoutParams klp = new LinearLayout.LayoutParams(-2, -2);
        klp.topMargin = px(20);
        klp.gravity = Gravity.CENTER_HORIZONTAL;
        col.addView(kal, klp);

        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(Theme.BG);
        scroll.setFillViewport(true);
        scroll.addView(col);

        // Kruisje rechtsboven, blijft staan bij scrollen; tik ergens anders blijft ook werken
        FrameLayout screen = new FrameLayout(this);
        screen.addView(scroll, new FrameLayout.LayoutParams(-1, -1));
        ImageButton close = Sluitknop.knop(this, new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                closeMoon();
            }
        });
        FrameLayout.LayoutParams clp = new FrameLayout.LayoutParams(px(Sluitknop.MAAT), px(Sluitknop.MAAT), Gravity.TOP | Gravity.END);
        clp.setMargins(0, px(8), px(8), 0);
        screen.addView(close, clp);
        moonScreen = screen;
        setMoonBack(true);
        root.addView(moonScreen, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT));
    }


    /** "vandaag", "morgen" of "di 29 dec". */
    private static String tideDayText(int i, GetijMaand.Info g) {
        if (i == g.today) return L.t("vandaag");
        if (i == g.today + 1) return L.t("morgen");
        java.util.Calendar c = java.util.Calendar.getInstance();
        c.setTimeInMillis((g.dayStarts[i] + 12 * 3600) * 1000L);
        return Format.days()[c.get(java.util.Calendar.DAY_OF_WEEK) - 1] + " " + c.get(java.util.Calendar.DAY_OF_MONTH) + " "
                + Format.months()[c.get(java.util.Calendar.MONTH)];
    }

    /** Staafjes per dag, vandaag tegenover gemiddeld, en de springtij- en doodtijdag van dit meetpunt. */
    private void showTideMonth(LinearLayout box, GetijMaand.Info g, TextView heading, TextView springNeapDays) {
        if (!g.tidal()) {
            TextView t = text(14, Theme.DIM, Typeface.NORMAL);
            t.setText(L.t("Hier is nauwelijks getij (gemiddeld {0} cm).", g.mean));
            box.addView(centered(t), new LinearLayout.LayoutParams(-1, -2));
            return;
        }
        // Is het vandaag springtij of doodtij bij dit meetpunt, dan zegt de kop dat ook (niet "Naar doodtij"
        // met "Doodtij vandaag" eronder).
        if (g.spring == g.today) {
            heading.setText(L.t("Springtij"));
            heading.setTextColor(Theme.MEAS);
        } else if (g.neap == g.today) {
            heading.setText(L.t("Doodtij"));
            heading.setTextColor(Theme.LEG);
        }
        // De eerstvolgende springtij- of doodtijdag van hier; die kan een paar dagen schuiven t.o.v. de maan
        int nextDay = -1;
        String nextWhat = null;
        if (g.spring > g.today) {
            nextDay = g.spring;
            nextWhat = L.t("springtij");
        }
        if (g.neap > g.today && (nextDay < 0 || g.neap < nextDay)) {
            nextDay = g.neap;
            nextWhat = L.t("doodtij");
        }
        if (nextDay > 0) {
            int days = nextDay - g.today;
            springNeapDays.setText(days <= 1 ? L.t("{0} over 1 dag", nextWhat) : L.t("{0} over {1} dagen", nextWhat, days));
            if (g.spring != g.today && g.neap != g.today) {
                heading.setText(nextDay == g.spring ? L.t("Naar springtij") : L.t("Naar doodtij"));
                heading.setTextColor(Theme.TEXT);
            }
        } else {
            springNeapDays.setText(" ");
            if (g.spring != g.today && g.neap != g.today) heading.setText(" ");
        }
        RangeBarsView bars = new RangeBarsView(this, g);
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-1, px(90));
        bp.bottomMargin = px(12);
        box.addView(bars, bp);
        int r = g.todayRange();
        if (r != GetijMaand.NONE) {
            long pct = Math.round((double) (r - g.mean) / g.mean * 100);
            SpannableStringBuilder sb = new SpannableStringBuilder();
            span(sb, L.t("Vandaag") + " ", Theme.STN);
            sb.append(r + " cm");
            span(sb, "   " + L.t("gemiddeld {0} cm", g.mean), Theme.DIM);
            if (pct != 0) span(sb, "  " + (pct > 0 ? L.t("({0}% meer)", pct) : L.t("({0}% minder)", -pct)), Theme.DIM);
            box.addView(tideRow(sb), new LinearLayout.LayoutParams(-1, -2));
        }
        tideDayRow(box, L.t("Springtij"), g.spring, g, Theme.MEAS);
        tideDayRow(box, L.t("Doodtij"), g.neap, g, Theme.ASTRO);
        TextView note = text(13, Theme.DIM, Typeface.NORMAL);
        note.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        note.setText(L.t("verschil tussen hoog- en laagwater per dag volgens het astronomisch getij van Rijkswaterstaat; gemiddeld over {0} dagen", g.known()));
        note.setPadding(0, px(8), 0, 0);
        box.addView(centered(note), new LinearLayout.LayoutParams(-1, -2));
    }

    private void tideDayRow(LinearLayout box, String label, int i, GetijMaand.Info g, int color) {
        if (i < 0) return;
        SpannableStringBuilder sb = new SpannableStringBuilder();
        span(sb, label, color);
        sb.append("   " + tideDayText(i, g));
        if (g.ranges[i] != GetijMaand.NONE) span(sb, "   " + g.ranges[i] + " cm", Theme.DIM);
        box.addView(tideRow(sb), new LinearLayout.LayoutParams(-1, -2));
    }

    private TextView tideRow(CharSequence s) {
        TextView t = text(17, Theme.TEXT, Typeface.NORMAL);
        t.setText(s);
        t.setPadding(0, px(4), 0, px(4));
        return centered(t);
    }

    private TextView twilightRow(String what, Astro.RiseSet rs) {
        SpannableStringBuilder sb = new SpannableStringBuilder();
        span(sb, what, Theme.STN);
        span(sb, "   ", Theme.DIM);
        sb.append(rs.rise != 0 ? Format.clock(rs.rise) : "–");
        span(sb, "\u00A0" + L.t("tot") + "\u00A0", Theme.DIM);
        sb.append(rs.set != 0 ? Format.clock(rs.set) : "–");
        TextView t = text(15, Theme.TEXT, Typeface.NORMAL);
        t.setText(sb);
        t.setPadding(0, px(3), 0, px(3));
        return t;
    }

    private KalenderScreen kalenderScreen;

    /** Getijkalender van het meetpunt (of de buur waar het astronomisch getij vandaan komt). */
    private void openKalender() {
        if (kalenderScreen != null) return;
        Stations.Station st = kalenderStation();
        kalenderScreen = new KalenderScreen(this, new KalenderScreen.Host() {
            @Override
            public void close() {
                closeKalender();
            }

            @Override
            public void style(AlertDialog d) {
                showStyled(d);
            }

            @Override
            public void pickStation() {
                MainActivity.this.pickStation();
            }
        }, Rws.POOL, st, station, nowMs() / 1000L);
        root.addView(kalenderScreen, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT));
        applyNight(kalenderScreen);
        setMoonBack(true);
    }

    /** Meetpunt van de getijkalender: waar het astronomisch getij vandaan komt. */
    private Stations.Station kalenderStation() {
        return shown.astroFrom != null ? shown.astroFrom : KalenderScreen.bron(station);
    }

    private void closeKalender() {
        if (kalenderScreen == null) return;
        root.removeView(kalenderScreen);
        kalenderScreen = null;
        if (moonScreen == null) setMoonBack(false);
    }

    private static TextView centered(TextView t) {
        t.setGravity(Gravity.CENTER);
        return t;
    }

    private void closeMoon() {
        if (moonScreen == null) return;
        root.removeView(moonScreen);
        moonScreen = null;
        if (kalenderScreen == null) setMoonBack(false);
    }

    private static double daysUntil(double phase, double target) {
        double d = target - phase;
        if (d < 0) d += 1;
        return d * WaterData.SYNODIC;
    }

    private TextView riseSetRow(String what, Astro.RiseSet rs) {
        SpannableStringBuilder sb = new SpannableStringBuilder();
        span(sb, what, Theme.STN);
        span(sb, "   " + L.t("op") + "\u00A0", Theme.DIM);  // tijd niet los op een volgende regel
        sb.append(rs.rise != 0 ? Format.clock(rs.rise) : "–");
        span(sb, "   " + L.t("onder") + "\u00A0", Theme.DIM);
        sb.append(rs.set != 0 ? Format.clock(rs.set) : "–");
        TextView t = text(17, Theme.TEXT, Typeface.NORMAL);
        t.setText(sb);
        t.setPadding(0, px(4), 0, px(4));
        return t;
    }

    private static void span(SpannableStringBuilder sb, String s, int color) {
        int start = sb.length();
        sb.append(s);
        sb.setSpan(new ForegroundColorSpan(color), start, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
    }
}
