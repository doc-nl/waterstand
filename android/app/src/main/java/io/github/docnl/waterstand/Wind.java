package io.github.docnl.waterstand;

import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Wind bij het meetpunt: windkracht (Beaufort), richting en stoten van Open-Meteo.
 * Open-Meteo kiest het beste weermodel voor de plek (in Nederland o.a. KNMI Harmonie).
 * De gegevens zijn CC BY 4.0: de app noemt Open-Meteo met een link. Werkt ook bij Belgische en
 * Duitse meetpunten. Zelfde logica als Wind.swift van de iOS-app.
 */
public final class Wind {
    private Wind() {}

    public static final class Hour {
        public final long t;
        public final double speed;  // m/s, gemiddeld op 10 m hoogte
        public final double gust;   // m/s, stoten
        public final double from;   // graden, waar de wind vandaan komt

        Hour(long t, double speed, double gust, double from) {
            this.t = t;
            this.speed = speed;
            this.gust = gust;
            this.from = from;
        }
    }

    public static final class Info {
        /** De huidige waarde (model, kwartierwaarde van Open-Meteo). */
        public final Hour now;
        /** Verwachting per uur voor de komende 24 uur. */
        public final List<Hour> hours;

        Info(Hour now, List<Hour> hours) {
            this.now = now;
            this.hours = hours;
        }
    }

    /** Haalt de wind op de plek van het meetpunt (blokkeert); null als het niet lukt. */
    static Info fetch(double lat, double lon) {
        try {
            HttpURLConnection con = (HttpURLConnection) new URL(url(lat, lon)).openConnection();
            con.setConnectTimeout(20000);
            con.setReadTimeout(30000);
            con.setUseCaches(false);
            con.setRequestProperty("Accept", "application/json");
            if (con.getResponseCode() != 200) return null;
            try (InputStream in = con.getInputStream()) {
                return parse(Rws.readAll(in, con.getContentLength(), "wind"));
            }
        } catch (IOException | RuntimeException e) {
            return null;
        }
    }

    static String url(double lat, double lon) {
        String vars = "wind_speed_10m,wind_direction_10m,wind_gusts_10m";
        // Afgerond op 2 decimalen (ruim 1 km): meer is niet nodig voor het weermodel
        return String.format(Locale.ROOT, "https://api.open-meteo.com/v1/forecast?latitude=%.2f&longitude=%.2f", lat, lon)
                + "&current=" + vars + "&hourly=" + vars
                + "&wind_speed_unit=ms&timeformat=unixtime&forecast_hours=25";
    }

    /** Leest het antwoord van Open-Meteo. Apart, zodat het zonder netwerk te testen is. */
    static Info parse(String body) {
        try {
            JSONObject doc = new JSONObject(body);
            JSONObject cur = doc.getJSONObject("current");
            double cs = cur.getDouble("wind_speed_10m");
            double cg = cur.isNull("wind_gusts_10m") ? cs : cur.optDouble("wind_gusts_10m", cs);
            Hour now = new Hour(cur.getLong("time"), cs, Math.max(cs, cg), cur.getDouble("wind_direction_10m"));
            List<Hour> hours = new ArrayList<>();
            JSONObject h = doc.optJSONObject("hourly");
            if (h != null) {
                JSONArray time = h.getJSONArray("time"), sp = h.getJSONArray("wind_speed_10m"),
                        dir = h.getJSONArray("wind_direction_10m"), gu = h.getJSONArray("wind_gusts_10m");
                for (int i = 0; i < time.length() && i < sp.length() && i < dir.length() && i < gu.length(); ++i) {
                    if (sp.isNull(i) || dir.isNull(i)) continue;
                    double s = sp.getDouble(i);
                    hours.add(new Hour(time.getLong(i), s, gu.isNull(i) ? s : gu.getDouble(i), dir.getDouble(i)));
                }
            }
            return new Info(now, hours);
        } catch (JSONException e) {
            return null;
        }
    }

    // ---- Rekenen en opmaak ----------------------------------------------------------------------

    /** Windkracht in Beaufort uit m/s (KNMI-grenzen). */
    static int bft(double ms) {
        double[] limits = {0.3, 1.6, 3.4, 5.5, 8.0, 10.8, 13.9, 17.2, 20.8, 24.5, 28.5, 32.7};
        int b = 0;
        for (double l : limits) if (ms >= l) b++;
        return b;
    }

    private static int sector(double deg) {
        return (int) Math.floor(((deg % 360) + 360 + 22.5) / 45) % 8;
    }

    /** Windrichting in acht streken: "ZW". */
    static String compass(double deg) {
        String[] names = {"N", "NO", "O", "ZO", "Z", "ZW", "W", "NW"};
        return L.t(names[sector(deg)]);
    }

    /** Richting voluit: "zuidwesten". */
    static String richtingVoluit(double deg) {
        String[] names = {"noorden", "noordoosten", "oosten", "zuidoosten", "zuiden", "zuidwesten", "westen", "noordwesten"};
        return L.t(names[sector(deg)]);
    }

    /** Pijl die laat zien waar de wind heen waait (zoals op een weerkaart): wind uit het zuidwesten = ↗. */
    static String arrow(double from) {
        String[] arrows = {"↓", "↙", "←", "↖", "↑", "↗", "→", "↘"};
        return arrows[sector(from)];
    }

    /** Stoten noemen we pas als ze minstens 2 Beaufort boven de gemiddelde wind liggen. */
    static boolean gustsWorthMentioning(Hour h) {
        return bft(h.gust) >= bft(h.speed) + 2;
    }

    /** Groot in de details: "ZW 4 Bft ↗" (zonder stoten). */
    static String headline(Hour h) {
        int b = bft(h.speed);
        return b == 0 ? L.t("windstil") : L.t("{0} {1} Bft", compass(h.from), b) + " " + arrow(h.from);
    }

    /** Kort, voor de regel onder hoog- en laagwater: "ZW 4 Bft ↗" of "ZW 4 Bft ↗, stoten 6". */
    static String shortText(Hour h) {
        String s = headline(h);
        if (bft(h.speed) > 0 && gustsWorthMentioning(h)) s += ", " + L.t("stoten {0}", bft(h.gust));
        return s;
    }

    /** Voorgelezen tekst (TalkBack): "Wind ZW 4 Beaufort, stoten 6". */
    static String spoken(Hour h) {
        int b = bft(h.speed);
        if (b == 0) return L.t("Windstil");
        String s = L.t("Wind {0} {1} Beaufort", compass(h.from), b);
        if (gustsWorthMentioning(h)) s += ", " + L.t("stoten {0}", bft(h.gust));
        return s;
    }

    /** "6 m/s (22 km/u)" */
    static String speed(double ms) {
        return L.t("{0} m/s ({1} km/u)", Math.round(ms), Math.round(ms * 3.6));
    }

    /** Verwachting om de 3 uur voor de komende 12 uur, na de huidige waarde. */
    static List<Hour> outlook(Info info) {
        long start = info.now.t, next = start + 3 * 3600;
        List<Hour> out = new ArrayList<>();
        for (Hour h : info.hours) {
            if (h.t >= next - 1800 && h.t <= start + 12 * 3600 + 1800) {
                out.add(h);
                next = h.t + 3 * 3600;
            }
        }
        return out;
    }

    /** Hoogste stoot in de komende 12 uur, of null. */
    static Hour maxGust(Info info) {
        Hour best = null;
        for (Hour h : info.hours) {
            if (h.t > info.now.t && h.t <= info.now.t + 12 * 3600 && (best == null || h.gust > best.gust)) best = h;
        }
        return best;
    }
}
