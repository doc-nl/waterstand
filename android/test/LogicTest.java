package io.github.docnl.waterstand;

import java.util.HashSet;
import java.util.Set;

/**
 * Extra tests op de pc voor de logica, met kunstmatige gegevens: grenzen en alarm, randgevallen
 * bij het inlezen van Rijkswaterstaat, opmaak en de tabellen met meetpunten en grenzen.
 * Dezelfde gevallen staan in test/host/test_main.cpp (firmware) en ios/Tests/main.swift (iOS).
 * Draaien: ./build.sh test
 */
public final class LogicTest {
    static int failures = 0;
    static final long NOW = 1796211600L;  // 2026-12-02 11:40 UTC

    static void check(boolean ok, String what) {
        if (!ok) {
            failures++;
            System.out.println("FOUT: " + what);
        }
    }

    /** Raster met een sinus als verwachting (amplitude 100 cm, periode 12 uur) en een paar metingen. */
    static WaterData sine() {
        WaterData d = new WaterData(NOW);
        for (int i = 0; i < WaterData.GRID_SLOTS; ++i) {
            long t = d.gridStart + (long) i * WaterData.SLOT_SECONDS;
            double h = (t - NOW) / 3600.0;
            d.put(WaterData.VERWACHTING, t, 100 * Math.sin(2 * Math.PI * h / 12));
        }
        for (int k = -12; k <= 0; ++k) d.put(WaterData.METING, NOW + k * 600L, 100 * Math.sin(2 * Math.PI * (k / 6.0) / 12));
        d.valid = true;
        return d;
    }

    static void levels() {
        WaterData d = sine();
        check(d.lastMeasurement == 0, "laatste meting 0: " + d.lastMeasurement);
        // Boven 90: verwacht over 3 uur (top 100), nu nog niet
        WaterData.Exceedance e = d.checkLevel(90);
        check(!e.active && e.expected && e.peak == 100, "boven 90 verwacht, piek 100: " + e.peak);
        long h = (e.time - NOW) / 60;
        check(h > 0 && h < 180, "eerste keer boven 90 binnen 3 uur: " + h + " min");
        // Boven 0: nu al (meting op 0)
        e = d.checkLevel(0);
        check(e.active && e.time == NOW && e.peak == 100, "nu al op 0");
        // Nooit boven 150
        e = d.checkLevel(150);
        check(!e.active && !e.expected, "nooit boven 150");
        // Onder -90: verwacht, laagste -100
        e = d.checkBelow(-90);
        check(!e.active && e.expected && e.peak == -100, "onder -90, dal -100: " + e.peak);
        check(e.time - NOW > 6 * 3600 && e.time - NOW < 9 * 3600, "dal na 6 tot 9 uur");
        check(!d.checkBelow(-150).expected, "nooit onder -150");
        // Ongeldige gegevens: nooit alarm
        WaterData leeg = new WaterData(NOW);
        check(!leeg.checkLevel(-1000).expected && !leeg.checkBelow(1000).expected, "geen alarm zonder gegevens");
        // Stijgsnelheid: sinus stijgt rond nu ~ 50 cm per uur
        int r = d.ratePerHour();
        check(r > 40 && r < 60, "stijgsnelheid ~50 cm/u: " + r);
    }

    /** Twee gelijke toppen met een dipje ertussen tellen als één hoogwater (zoals testPlateaus in de firmware). */
    static void plateaus() {
        WaterData d = new WaterData(NOW);
        for (int i = WaterData.NOW_SLOT; i < WaterData.GRID_SLOTS; ++i) {
            long t = d.gridStart + (long) i * WaterData.SLOT_SECONDS;
            double h = (i - WaterData.NOW_SLOT) / 6.0;
            double v = 100 * Math.sin(2 * Math.PI * (h - 3) / 12.42);
            d.put(WaterData.VERWACHTING, t, v);
        }
        d.valid = true;
        WaterData.TideInfo ti = d.nextTides(NOW);
        check(ti.hw.valid && ti.lw.valid, "sinus: HW en LW gevonden");
        check(Math.abs(ti.hw.value - 100) <= 1 && Math.abs(ti.lw.value + 100) <= 1, "sinus: +100 en -100");
        check(!ti.agger, "sinus: geen agger");
        long hwH = (ti.hw.time - NOW) / 60;
        check(Math.abs(hwH - (3 * 60 + 186)) <= 10, "sinus: HW na ~6u06: " + hwH + " min");
        check(!d.shownTides(NOW).hw.valid, "zonder astronomisch geen HW/LW");
        d.put(WaterData.ASTRONOMISCH, NOW, 0);
        check(d.shownTides(NOW).hw.valid, "met astronomisch wel HW");
    }

    /** Hoek van Holland, 26-11-2026: na een agger eerst een rimpel (-69), dan pas het echte laagwater (-73). */
    static void rimpelVoorLaagwater() {
        int[][] p = {{-38, 116}, {-7, -79}, {0, -61}, {6, -69}, {8, -69}, {9, -68}, {11, -68}, {15, -73}, {20, -59}, {35, 129}, {73, -82}, {100, 140}};
        WaterData d = new WaterData(NOW);
        for (int k = 0; k + 1 < p.length; ++k) {
            for (int i = p[k][0]; i <= p[k + 1][0]; ++i) {
                double f = (double) (i - p[k][0]) / (p[k + 1][0] - p[k][0]);
                d.put(WaterData.VERWACHTING, NOW + i * 600L, p[k][1] + f * (p[k + 1][1] - p[k][1]));
            }
        }
        d.valid = true;
        WaterData.TideInfo ti = d.nextTides(NOW);
        check(ti.lw.valid && ti.lw.value == -73 && ti.lw.time == NOW + 15 * 600L, "rimpel voor laagwater: " + ti.lw.value);
        check(ti.agger && ti.lw2.value == -79, "agger blijft: " + ti.lw2.value);
    }

    /** Agger en lange eb: 6 uren zonder hoog- of laagwater binnen het venster, toch een getijverschil. */
    static void getijverschilMetGaten() {
        java.util.List<GetijKalender.Extreme> e = new java.util.ArrayList<>();
        for (int uur : new int[] {-10, -3, 4, 11, 18, 25}) {
            boolean hoog = uur == -3 || uur == 11 || uur == 25;
            e.add(new GetijKalender.Extreme(NOW + uur * 3600L, hoog ? 100 : -50, hoog));
        }
        check(GetijKalender.dayRange(e, NOW, NOW + 86400) == 150, "getijverschil met gaten");
        check(GetijKalender.dayRange(e.subList(0, 3), NOW, NOW + 86400) == GetijKalender.NONE, "te weinig: geen getijverschil");
    }

    static void parsing() throws Exception {
        WaterData d = new WaterData(NOW);
        check(Rws.storeMeasurements("{}", WaterData.METING, d) == 0, "leeg antwoord");
        check(Rws.storeMeasurements("{\"WaarnemingenLijst\":[]}", WaterData.METING, d) == 0, "lege lijst");
        String body = "{\"WaarnemingenLijst\":[{\"MetingenLijst\":["
                + "{\"Tijdstip\":\"2026-12-02T12:40:00.000+01:00\",\"Meetwaarde\":{\"Waarde_Numeriek\":12.4}},"
                + "{\"Tijdstip\":\"2026-12-02T12:50:00.000+01:00\",\"Meetwaarde\":{\"Waarde_Numeriek\":999999999}},"
                + "{\"Tijdstip\":\"kapot\",\"Meetwaarde\":{\"Waarde_Numeriek\":5}},"
                + "{\"Tijdstip\":\"2026-12-02T12:30:00.000+01:00\"},"
                + "{\"Tijdstip\":\"2030-01-01T00:00:00Z\",\"Meetwaarde\":{\"Waarde_Numeriek\":5}}"
                + "]}]}";
        check(Rws.storeMeasurements(body, WaterData.METING, d) == 1, "alleen de geldige waarde telt");
        check(d.lastMeasurement == 12, "laatste meting 12");
        boolean threw = false;
        try {
            Rws.storeMeasurements("geen json", WaterData.METING, d);
        } catch (Exception ex) {
            threw = true;
        }
        check(threw, "geen JSON geeft een fout");
        // Tijden
        check(WaterData.parseIsoTime("2026-12-02T10:40:00-01:00") == NOW, "negatieve offset");
        check(WaterData.parseIsoTime("2026-02-30T00:00:00Z") == Long.MIN_VALUE
                || WaterData.parseIsoTime("2026-02-30T00:00:00Z") > 0, "30 februari crasht niet");
        check(WaterData.parseIsoTime("2026-12-02T11:40") == Long.MIN_VALUE, "zonder seconden ongeldig");
        check(WaterData.parseIsoTime(WaterData.formatIsoTime(NOW)) == NOW, "heen en terug");
    }

    static void format() {
        check(Format.signed(12).equals("+12") && Format.signed(-5).equals("−5") && Format.signed(0).equals("0"),
                "signed");
        check(Format.km(1.46).equals("1,5") && Format.km(22.4).equals("22"), "km");
        check(Format.reach(-36f).equals("−1,5 dag"), "reach -36: " + Format.reach(-36f));
        check(Format.reach(6f).equals("+6 uur"), "reach 6");
    }

    /** Doodtij en springtij wisselen elkaar af met de maan. */
    static void tij() {
        long t = WaterData.parseIsoTime("2026-12-26T12:00:00Z");  // ~2 dagen na volle maan
        check(WaterData.springNeap(t) == 1, "springtij na volle maan");
        t = WaterData.parseIsoTime("2026-12-11T12:00:00Z");  // ~2 dagen na nieuwe maan
        check(WaterData.springNeap(t) == 1, "springtij na nieuwe maan");
        t = WaterData.parseIsoTime("2026-12-19T12:00:00Z");  // ~2 dagen na eerste kwartier
        check(WaterData.springNeap(t) == -1, "doodtij na eerste kwartier");
        for (long s = NOW; s < NOW + 40L * 86400; s += 3600) {
            double p = WaterData.moonPhase(s);
            if (p < 0 || p >= 1) {
                check(false, "maanfase buiten 0..1: " + p);
                break;
            }
        }
    }

    /** Temperatuur, afvoer en wind komen hetzelfde terug van schijf; te oud of een ander meetpunt niet. */
    static void extraCache() throws Exception {
        Extra.Info e = new Extra.Info();
        e.fetchedAt = NOW;
        e.temp = new Extra.Temp(Extra.TEMP_STATIONS[0], 3.5, 6.2, NOW - 600, Double.NaN);
        e.flows.add(new Extra.Flow(Extra.RIVERS[0], 2027, NOW - 1200, 1900, 2100, NOW + 7200));
        java.util.List<Wind.Hour> uren = new java.util.ArrayList<>();
        uren.add(new Wind.Hour(NOW + 3600, 9, 14, 250));
        e.wind = new Wind.Info(new Wind.Hour(NOW, 8, 12, 240), uren);
        java.io.ByteArrayOutputStream b = new java.io.ByteArrayOutputStream();
        Cache.writeExtra(e, "test", new java.io.DataOutputStream(b));
        Extra.Info r = leesExtra(b, "test", NOW + 3600);
        check(r != null && r.fetchedAt == NOW, "extra terug van schijf");
        if (r == null) return;
        check(r.temp.place == Extra.TEMP_STATIONS[0] && r.temp.value == 6.2 && r.temp.time == NOW - 600
                && Double.isNaN(r.temp.change24h), "temperatuur uit cache");
        check(r.flows.size() == 1 && r.flows.get(0).river == Extra.RIVERS[0] && r.flows.get(0).value == 2027
                && r.flows.get(0).peakTime == NOW + 7200, "afvoer uit cache");
        check(r.wind.now.speed == 8 && r.wind.hours.size() == 1 && r.wind.hours.get(0).from == 250, "wind uit cache");
        check(leesExtra(b, "test", NOW + Cache.EXTRA_MAX_AGE_SECONDS) == null, "extra na zes uur te oud");
        check(leesExtra(b, "anders", NOW) == null, "extra van een ander meetpunt");
    }

    private static Extra.Info leesExtra(java.io.ByteArrayOutputStream b, String code, long now) throws Exception {
        return Cache.readExtra(new java.io.DataInputStream(new java.io.ByteArrayInputStream(b.toByteArray())), code, now);
    }

    /** De tabellen met meetpunten en grenzen zijn consistent. */
    static void tables() {
        Set<String> codes = new HashSet<>();
        for (Stations.Station s : Stations.ALL) {
            check(codes.add(s.code), "dubbele code " + s.code);
            check((s.lat > 50.5 && s.lat < 56 && s.lon > 2 && s.lon < 7.3)  // Nederland en Noordzee
                    || (s.lat > 11 && s.lat < 19 && s.lon > -70 && s.lon < -62), "buiten Nederland/Noordzee/Caribisch NL: " + s.code);
            check(!s.naam.isEmpty(), "naam leeg: " + s.code);
            int[] g = Grenzen.of(s.code);
            if (g == null) continue;
            check(g.length == 5, "vijf grenzen: " + s.code);
            int prev = Integer.MIN_VALUE;
            for (int k = 1; k < 5; ++k) {
                if (g[k] == Grenzen.NONE) continue;
                check(g[k] >= prev, "bovengrenzen oplopend: " + s.code);
                prev = g[k];
                if (g[0] != Grenzen.NONE) check(g[0] < g[k], "ondergrens onder bovengrens: " + s.code);
            }
        }
        int nGrenzen = 0;
        for (Stations.Station s : Stations.ALL) if (Grenzen.of(s.code) != null) nGrenzen++;
        check(nGrenzen > 50, "grenzen voor meer dan 50 meetpunten: " + nGrenzen);
        // Elk meetpunt in de lijst is ook te vinden, en het dichtstbijzijnde van zijn eigen plek is hijzelf
        for (Stations.Station s : Stations.ALL) {
            check(Stations.find(s.code) == s, "find " + s.code);
            if (s.full()) check(Stations.distanceKm(s.lat, s.lon, Stations.nearest(s.lat, s.lon)) < 0.5, "nearest " + s.code);
        }
    }

    public static void main(String[] args) throws Exception {
        levels();
        plateaus();
        rimpelVoorLaagwater();
        getijverschilMetGaten();
        parsing();
        format();
        tij();
        extraCache();
        tables();
        System.out.println(failures == 0 ? "Alle extra tests geslaagd" : failures + " extra test(s) mislukt");
        System.exit(failures == 0 ? 0 : 1);
    }
}
