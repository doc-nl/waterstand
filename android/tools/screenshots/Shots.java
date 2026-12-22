package io.github.docnl.waterstand;

import static org.robolectric.Shadows.shadowOf;

import android.app.Activity;
import android.app.Dialog;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.os.Looper;
import android.text.TextPaint;
import android.text.TextUtils;
import android.view.View;
import android.view.ViewGroup;

import java.io.File;
import java.io.FileOutputStream;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.Calendar;
import java.util.TimeZone;

import org.json.JSONArray;
import org.json.JSONObject;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
import org.robolectric.android.controller.ActivityController;
import org.robolectric.annotation.Config;
import org.robolectric.annotation.GraphicsMode;
import org.robolectric.annotation.Implementation;
import org.robolectric.annotation.Implements;
import org.robolectric.annotation.LooperMode;
import org.robolectric.shadows.ShadowDialog;

/** Schermafdrukken voor Google Play: Hoek van Holland, do 26 nov 2026 09:41, echte gegevens van RWS. Zie maak.sh. */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 34, qualifiers = "w432dp-h864dp-night-400dpi", shadows = Shots.EchteEllipsis.class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@LooperMode(LooperMode.Mode.PAUSED)
public class Shots {
    static final File OUT = new File(System.getProperty("shots.out"));
    static final String ONLY = System.getProperty("shots.only", "");
    /**
     * Wind van het demotijdstip (de app zelf vraagt alleen de wind van nu), opgehaald met
     * https://historical-forecast-api.open-meteo.com/v1/forecast?latitude=51.98&longitude=4.12
     * &start_date=2026-11-26&end_date=2026-11-27&hourly=wind_speed_10m,wind_direction_10m,wind_gusts_10m
     * &wind_speed_unit=ms&timeformat=unixtime
     */
    static final String WIND = System.getProperty("shots.wind", "");
    /** Ander scherm om de opmaak te testen, bijvoorbeeld "w360dp-h720dp-night-xxhdpi". */
    static final String SCHERM = System.getProperty("shots.scherm", "");
    static String taal = "nl";

    /** Robolectric kort tekst standaard af op aantal tekens in plaats van op breedte; een toestel meet. */
    @Implements(TextUtils.class)
    public static class EchteEllipsis {
        @Implementation
        protected static CharSequence ellipsize(CharSequence t, TextPaint p, float max, TextUtils.TruncateAt waar) {
            String s = t.toString();
            if (p.measureText(s) <= max) return t;
            int n = s.length();
            while (n > 0 && p.measureText(s.substring(0, n) + "\u2026") > max) n--;
            return s.substring(0, n) + "\u2026";
        }
    }

    /** Schuifbalken vervagen op een toestel vanzelf. */
    static void zonderBalken(View v) {
        v.setVerticalScrollBarEnabled(false);
        if (v instanceof ViewGroup) {
            for (int i = 0; i < ((ViewGroup) v).getChildCount(); i++) zonderBalken(((ViewGroup) v).getChildAt(i));
        }
    }

    interface Setup {
        void run(MainActivity a) throws Exception;
    }

    static long demoMs() {
        Calendar c = Calendar.getInstance(TimeZone.getTimeZone("Europe/Amsterdam"));
        c.clear();
        c.set(2026, Calendar.NOVEMBER, 26, 9, 41, 0);
        return c.getTimeInMillis();
    }

    static void pump(long ms) throws InterruptedException {
        long end = System.currentTimeMillis() + ms;
        while (System.currentTimeMillis() < end) {
            shadowOf(Looper.getMainLooper()).idle();
            Thread.sleep(50);
        }
        shadowOf(Looper.getMainLooper()).idle();
    }

    static Object field(Object o, String name) throws Exception {
        Field f = MainActivity.class.getDeclaredField(name);
        f.setAccessible(true);
        return f.get(o);
    }

    static void call(Object o, String name) throws Exception {
        Method m = MainActivity.class.getDeclaredMethod(name);
        m.setAccessible(true);
        m.invoke(o);
    }

    static SharedPreferences.Editor prefs() {
        return RuntimeEnvironment.getApplication().getSharedPreferences("waterstand", 0).edit();
    }

    /** Vult de wind van het demotijdstip in, in dezelfde vorm als het antwoord dat de app normaal krijgt. */
    static void wind(MainActivity a) throws Exception {
        if (WIND.isEmpty()) return;
        JSONObject doc = new JSONObject(new String(java.nio.file.Files.readAllBytes(new File(WIND).toPath()), "UTF-8"));
        JSONObject h = doc.getJSONObject("hourly"), cur = new JSONObject(), uren = new JSONObject();
        JSONArray time = h.getJSONArray("time");
        long now = demoMs() / 1000L;
        int at = 0;
        for (int i = 0; i < time.length(); i++) {
            if (Math.abs(time.getLong(i) - now) < Math.abs(time.getLong(at) - now)) at = i;
        }
        for (String k : new String[] {"time", "wind_speed_10m", "wind_direction_10m", "wind_gusts_10m"}) {
            JSONArray rest = new JSONArray();
            for (int i = at; i < time.length(); i++) rest.put(h.getJSONArray(k).get(i));
            uren.put(k, rest);
            cur.put(k, k.equals("time") ? now : h.getJSONArray(k).get(at));
        }
        Extra.Info e = (Extra.Info) field(a, "extra");
        if (e == null) throw new IllegalStateException("geen temperatuur en afvoer opgehaald");
        e.wind = Wind.parse(new JSONObject().put("current", cur).put("hourly", uren).toString());
        call(a, "renderExtra");
    }

    void shot(String name, Setup before, Setup after, long waitMs) throws Exception {
        if (!ONLY.isEmpty() && !name.startsWith(ONLY)) return;
        MainActivity.clockOverrideMs = demoMs();
        SharedPreferences p = RuntimeEnvironment.getApplication().getSharedPreferences("waterstand", 0);
        p.edit().clear().putString("station", "hoekvanholland")
                .putLong("lat", Double.doubleToLongBits(51.9790)).putLong("lon", Double.doubleToLongBits(4.1330))
                .putBoolean("extra", true).putString("taal", taal).commit();
        // Elke opname vers ophalen: geen cache van de vorige opname (of van de widgets)
        deleteTree(RuntimeEnvironment.getApplication().getCacheDir());
        if (!SCHERM.isEmpty()) RuntimeEnvironment.setQualifiers(SCHERM);
        ActivityController<MainActivity> ac = Robolectric.buildActivity(MainActivity.class);
        if (before != null) before.run(null);
        MainActivity a = ac.setup().get();
        pump(8000);
        wind(a);
        pump(500);
        if (after != null) {
            after.run(a);
            pump(waitMs);
        }
        save(a, name);
        ac.pause().stop().destroy();
        ShadowDialog.reset();
    }

    static void deleteTree(File f) {
        File[] k = f.listFiles();
        if (k != null) for (File c : k) deleteTree(c);
        if (!f.equals(RuntimeEnvironment.getApplication().getCacheDir())) f.delete();
    }

    static void save(Activity a, String name) throws Exception {
        View root = a.getWindow().getDecorView();
        int w = root.getWidth(), h = root.getHeight();
        Bitmap bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(bmp);
        c.drawColor(Theme.BG);
        zonderBalken(root);
        root.draw(c);
        Dialog d = ShadowDialog.getLatestDialog();
        if (d != null && d.isShowing()) {
            c.drawColor(0x99000000);
            View dv = d.getWindow().getDecorView();
            zonderBalken(dv);
            int dw = dv.getWidth() > 0 ? dv.getWidth() : w;
            int dh = dv.getHeight();
            if (dh <= 0 || dh > h) {
                dv.measure(View.MeasureSpec.makeMeasureSpec(dw, View.MeasureSpec.EXACTLY),
                        View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.AT_MOST));
                dv.layout(0, 0, dv.getMeasuredWidth(), dv.getMeasuredHeight());
                dw = dv.getMeasuredWidth();
                dh = dv.getMeasuredHeight();
            }
            c.save();
            c.translate((w - dw) / 2f, (h - dh) / 2f);
            dv.draw(c);
            c.restore();
        }
        if (RuntimeEnvironment.getApplication().getSharedPreferences("waterstand", 0).getInt("night", 0) == 1) {
            // Nachtfilter zoals applyNight() (een laag met kleurfilter tekent niet mee in een bitmap)
            android.graphics.ColorMatrix m = new android.graphics.ColorMatrix();
            m.setSaturation(0);
            android.graphics.ColorMatrix red = new android.graphics.ColorMatrix();
            red.setScale(0.8f, 0.1f, 0.06f, 1f);
            m.postConcat(red);
            android.graphics.Paint pt = new android.graphics.Paint();
            pt.setColorFilter(new android.graphics.ColorMatrixColorFilter(m));
            Bitmap out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
            new Canvas(out).drawBitmap(bmp, 0, 0, pt);
            bmp = out;
        }
        bewaar(bmp, name);
    }

    static void bewaar(Bitmap bmp, String name) throws Exception {
        File dir = new File(OUT, taal);
        dir.mkdirs();
        bmp.setHasAlpha(false);  // Google Play wil PNG zonder alfakanaal
        try (FileOutputStream f = new FileOutputStream(new File(dir, name + ".png"))) {
            bmp.compress(Bitmap.CompressFormat.PNG, 100, f);
        }
        System.out.println("SHOT " + taal + "/" + name + " " + bmp.getWidth() + "x" + bmp.getHeight());
    }

    static ChartView chart(MainActivity a) throws Exception {
        return (ChartView) field(a, "chart");
    }

    static WidgetRender.Entry entry(String code) throws Exception {
        WidgetRender.Entry e = new WidgetRender.Entry();
        e.now = demoMs() / 1000L;
        e.station = Stations.find(code);
        e.data = Rws.fetchWithFallback(e.station, false, Double.NaN, Double.NaN, e.now, null).data;
        return e;
    }

    /** De echte widgets (WidgetRender) op ware grootte onder elkaar, op een rustige achtergrond. */
    void widgets(String name) throws Exception {
        if (!ONLY.isEmpty() && !name.startsWith(ONLY)) return;
        final float s = 2.5f;
        final int w = 432, h = 864, klein = 176, tussen = 18, breed = 2 * klein + tussen;
        L.zet(taal);
        Bitmap bmp = Bitmap.createBitmap((int) (w * s), (int) (h * s), Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(bmp);
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        p.setShader(new LinearGradient(0, 0, 0, h * s, 0xFF1A4D6B, 0xFF081A2B, Shader.TileMode.CLAMP));
        c.drawRect(0, 0, w * s, h * s, p);
        p.setShader(null);
        p.setColor(0xFFFFFFFF);
        p.setTextSize(20 * s);
        p.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        p.setTextAlign(Paint.Align.CENTER);
        c.drawText(taal.equals("en") ? "Home screen widgets" : "Widgets voor je beginscherm", w * s / 2, 50 * s, p);
        WidgetRender.Entry hvh = entry("hoekvanholland"), vls = entry("vlissingen"), del = entry("delfzijl"),
                dor = entry("dordrecht.oudemaas.benedenmerwede");
        float x = (w - breed) / 2f * s, x2 = x + (klein + tussen) * s, y = 74 * s, stap = (klein + tussen) * s;
        c.drawBitmap(WidgetRender.render(WaterWidget.GETAL, hvh, klein, klein, s), x, y, null);
        c.drawBitmap(WidgetRender.render(WaterWidget.GRAFIEK, hvh, klein, klein, s), x2, y, null);
        c.drawBitmap(WidgetRender.render(WaterWidget.BREED, vls, breed, klein, s), x, y + stap, null);
        c.drawBitmap(WidgetRender.render(WaterWidget.GRAFIEK, del, klein, klein, s), x, y + 2 * stap, null);
        c.drawBitmap(WidgetRender.render(WaterWidget.GETAL, dor, klein, klein, s), x2, y + 2 * stap, null);
        c.drawBitmap(WidgetRender.render(WaterWidget.BREED, dor, breed, klein, s), x, y + 3 * stap, null);
        bewaar(bmp, name);
    }

    static Setup scherm(final String methode) {
        return new Setup() {
            public void run(MainActivity a) throws Exception {
                call(a, methode);
            }
        };
    }

    @Test
    public void nederlands() throws Exception {
        taal = "nl";
        alles();
    }

    @Test
    public void engels() throws Exception {
        taal = "en";
        alles();
    }

    private void alles() throws Exception {
        shot("01-hoofdscherm", null, null, 0);
        shot("02-cursor-hoogwater", null, new Setup() {
            public void run(MainActivity a) throws Exception {
                chart(a).setCursor(5.82f);  // 15:30, het verwachte hoogwater
            }
        }, 1500);
        shot("03-getijkalender", null, scherm("openKalender"), 7000);
        shot("04-alarm-eigen-niveau", new Setup() {
            public void run(MainActivity a) {
                prefs().putInt("warn", 100).putInt("warnCustom", 100).commit();
            }
        }, null, 0);
        widgets("05-widgets");
        shot("06-alat-waterdiepte", new Setup() {
            public void run(MainActivity a) {
                prefs().putBoolean("alat", true).putInt("chartDepth", 250).commit();
            }
        }, null, 0);
        shot("07-zon-en-maan", null, scherm("openMoon"), 7000);
        shot("08-nachtmodus", new Setup() {
            public void run(MainActivity a) {
                prefs().putInt("night", 1).commit();
            }
        }, null, 0);
        // Reserve: Google Play neemt er hooguit acht
        shot("09-meetpunt-kiezen", null, scherm("pickStation"), 1500);
        shot("10-wind-en-water", null, scherm("showExtra"), 1500);
    }
}
