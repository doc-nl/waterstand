package io.github.docnl.waterstand;

import java.util.Calendar;
import java.util.TimeZone;

/**
 * Op- en ondergang van zon en maan, en de naam van de maanfase. Zelfde benaderingen als
 * src/astro.cpp van de firmware (ongeveer een minuut voor de zon, een paar minuten voor de maan).
 */
public final class Astro {
    private static final double RAD = Math.PI / 180.0;

    private Astro() {}

    /** Tijden in epoch-seconden; 0 als het die dag niet gebeurt. */
    public static final class RiseSet {
        public long rise, set;
    }

    private static double days2000(long t) {
        return (double) t / 86400.0 + 2440587.5 - 2451545.0;
    }

    private static double[] fromEcliptic(double lambda, double beta, double d) {
        double eps = (23.439 - 0.0000004 * d) * RAD;
        double l = lambda * RAD, b = beta * RAD;
        double ra = Math.atan2(Math.sin(l) * Math.cos(eps) - Math.tan(b) * Math.sin(eps), Math.cos(l));
        double dec = Math.asin(Math.sin(b) * Math.cos(eps) + Math.cos(b) * Math.sin(eps) * Math.sin(l));
        return new double[] {ra / RAD, dec / RAD};
    }

    private static double s(double deg) {
        return Math.sin(deg * RAD);
    }

    private static double c(double deg) {
        return Math.cos(deg * RAD);
    }

    private static double altitude(boolean moon, long t, double lat, double lon, double horizon) {
        double d = days2000(t);
        double h0;
        double[] p;
        if (moon) {
            double T = d / 36525.0;
            double lambda = 218.32 + 481267.881 * T + 6.29 * s(135.0 + 477198.87 * T)
                    - 1.27 * s(259.3 - 413335.36 * T) + 0.66 * s(235.7 + 890534.22 * T)
                    + 0.21 * s(269.9 + 954397.74 * T) - 0.19 * s(357.5 + 35999.05 * T)
                    - 0.11 * s(186.5 + 966404.03 * T);
            double beta = 5.13 * s(93.3 + 483202.02 * T) + 0.28 * s(228.2 + 960400.89 * T)
                    - 0.28 * s(318.3 + 6003.15 * T) - 0.17 * s(217.6 - 407332.21 * T);
            double par = 0.9508 + 0.0518 * c(135.0 + 477198.87 * T) + 0.0095 * c(259.3 - 413335.36 * T)
                    + 0.0078 * c(235.7 + 890534.22 * T) + 0.0028 * c(269.9 + 954397.74 * T);
            p = fromEcliptic(lambda, beta, d);
            h0 = 0.7275 * par - 0.5667;
        } else {
            double g = (357.529 + 0.98560028 * d) * RAD;
            double q = 280.459 + 0.98564736 * d;
            p = fromEcliptic(q + 1.915 * Math.sin(g) + 0.020 * Math.sin(2 * g), 0, d);
            h0 = -0.833;
        }
        double gmst = 280.46061837 + 360.98564736629 * d;
        double H = (gmst + lon - p[0]) * RAD;
        double alt = Math.asin(Math.sin(lat * RAD) * Math.sin(p[1] * RAD)
                + Math.cos(lat * RAD) * Math.cos(p[1] * RAD) * Math.cos(H));
        return alt / RAD - (Double.isNaN(horizon) ? h0 : horizon);
    }

    private static RiseSet scan(boolean moon, long day, double lat, double lon, TimeZone tz, double horizon) {
        Calendar cal = Calendar.getInstance(tz);
        cal.setTimeInMillis(day * 1000L);
        cal.set(Calendar.HOUR_OF_DAY, 0);
        cal.set(Calendar.MINUTE, 0);
        cal.set(Calendar.SECOND, 0);
        cal.set(Calendar.MILLISECOND, 0);
        long start = cal.getTimeInMillis() / 1000L;
        cal.add(Calendar.DAY_OF_MONTH, 1);
        long end = cal.getTimeInMillis() / 1000L;

        RiseSet r = new RiseSet();
        final int step = 600;
        double prev = altitude(moon, start, lat, lon, horizon);
        for (long t = start + step; t <= end; t += step) {
            double cur = altitude(moon, t, lat, lon, horizon);
            if ((prev < 0) != (cur < 0)) {
                long at = t - step + (long) (step * prev / (prev - cur));
                if (prev < 0 && r.rise == 0) r.rise = at;
                if (prev >= 0 && r.set == 0) r.set = at;
            }
            prev = cur;
        }
        return r;
    }

    public static RiseSet sun(long day, double lat, double lon, TimeZone tz) {
        return scan(false, day, lat, lon, tz, Double.NaN);
    }

    /**
     * Schemering: rise is het begin 's ochtends, set het eind 's avonds; de zon staat dan depth
     * graden onder de horizon (6 = burgerlijk, 12 = nautisch). 0 als het die dag niet zo donker
     * wordt (nautisch rond midzomer verder naar het noorden).
     */
    public static RiseSet twilight(long day, double lat, double lon, TimeZone tz, double depth) {
        return scan(false, day, lat, lon, tz, -depth);
    }

    public static RiseSet moon(long day, double lat, double lon, TimeZone tz) {
        return scan(true, day, lat, lon, tz, Double.NaN);
    }

    public static String phaseName(double p) {
        final double day = 1.5 / 29.53;
        if (p < day || p > 1 - day) return L.t("Nieuwe maan");
        if (Math.abs(p - 0.25) < day) return L.t("Eerste kwartier");
        if (Math.abs(p - 0.5) < day) return L.t("Volle maan");
        if (Math.abs(p - 0.75) < day) return L.t("Laatste kwartier");
        if (p < 0.25) return L.t("Wassende sikkel");
        if (p < 0.5) return L.t("Wassende maan");
        if (p < 0.75) return L.t("Afnemende maan");
        return L.t("Afnemende sikkel");
    }
}
