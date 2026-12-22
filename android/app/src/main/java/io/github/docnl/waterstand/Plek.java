package io.github.docnl.waterstand;

import android.content.Context;
import android.content.SharedPreferences;

/**
 * Laatst bekende plek van de telefoon, zodat de app en de widgets meteen het goede meetpunt tonen.
 * Staat in een eigen bestand dat niet meegaat in de reservekopie van Android (res/xml/backup_rules.xml
 * en data_extraction_rules.xml); de gewone instellingen gaan wel mee.
 */
final class Plek {
    private Plek() {}

    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("plek", Context.MODE_PRIVATE);
    }

    /** {lat, lon}, of null. Tot en met 4.8 stond de plek bij de instellingen: die verhuist hier. */
    static synchronized double[] laad(Context c) {
        SharedPreferences oud = c.getSharedPreferences("waterstand", Context.MODE_PRIVATE), p = prefs(c);
        if (oud.contains("lat")) {
            if (!p.contains("lat")) {
                p.edit().putLong("lat", oud.getLong("lat", 0)).putLong("lon", oud.getLong("lon", 0)).commit();
            }
            oud.edit().remove("lat").remove("lon").apply();
        }
        if (!p.contains("lat")) return null;
        return new double[] {Double.longBitsToDouble(p.getLong("lat", 0)), Double.longBitsToDouble(p.getLong("lon", 0))};
    }

    static void bewaar(Context c, double lat, double lon) {
        prefs(c).edit().putLong("lat", Double.doubleToLongBits(lat)).putLong("lon", Double.doubleToLongBits(lon)).apply();
    }
}
