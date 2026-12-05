package io.github.docnl.waterstand;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.TimeZone;

/**
 * Tests op de pc voor de logica (zonder Android): dezelfde gevallen als test/host van de firmware,
 * met echte antwoorden van Rijkswaterstaat. Draaien: ./build.sh test
 */
public final class HostTest {
    static int failures = 0;
    static final TimeZone NL = TimeZone.getTimeZone("Europe/Amsterdam");

    static void check(boolean ok, String what) {
        if (!ok) {
            failures++;
            System.out.println("FOUT: " + what);
        }
    }

    static String clock(long t) {
        SimpleDateFormat f = new SimpleDateFormat("HH:mm");
        f.setTimeZone(NL);
        return f.format(new Date(t * 1000L));
    }

    static WaterData load(String dir, String station, long now) throws Exception {
        WaterData d = new WaterData(now);
        for (int s = 0; s < WaterData.SERIES_COUNT; ++s) {
            String json = new String(Files.readAllBytes(Paths.get(dir, station + "_" + Rws.PROCES_TYPE[s] + ".json")),
                    StandardCharsets.UTF_8);
            int n = Rws.storeMeasurements(json, s, d);
            check(n > 60, station + " " + Rws.PROCES_TYPE[s] + ": " + n + " waarden");
        }
        d.valid = true;
        return d;
    }

    public static void main(String[] args) throws Exception {
        String fixtures = args.length > 0 ? args[0] : "test/fixtures";

        // Tijd
        check(WaterData.parseIsoTime("2026-12-02T12:40:00.000+01:00") == 1796211600L, "iso +01:00");
        check(WaterData.parseIsoTime("2026-12-02T11:40:00Z") == 1796211600L, "iso Z");
        check(WaterData.parseIsoTime("2026-07-01T14:00:00.000+02:00") == 1782907200L, "iso zomertijd");
        check(WaterData.parseIsoTime("2026-12-02 12:40") == Long.MIN_VALUE, "iso ongeldig");
        check(WaterData.parseIsoTime("") == Long.MIN_VALUE, "iso leeg");
        check(WaterData.formatIsoTime(1796211600L).equals("2026-12-02T11:40:00.000+00:00"), "iso formatteren");

        // Raster
        WaterData g = new WaterData(1796211600L);
        check(g.put(WaterData.METING, 1796211600L, 12.4), "put");
        check(g.values[WaterData.METING][WaterData.NOW_SLOT] == 12, "slot nu");
        check(!g.put(WaterData.METING, 1796211600L, 999999999), "ontbrekende waarde");
        check(!g.put(WaterData.VERWACHTING, g.gridStart - 600, 1), "voor raster");

        // Meetpunten
        check(Stations.nearest(51.977, 4.12).code.equals("hoekvanholland"), "dichtstbij HvH");
        check(Stations.nearest(53.17, 5.41).code.equals("harlingen.waddenzee"), "dichtstbij Harlingen");
        check(Stations.distanceKm(51.8133, 4.6901, Stations.find("dordrecht.oudemaas.benedenmerwede")) < 5, "Dordrecht");
        check(Stations.find("bestaatniet") == null, "onbekend meetpunt");
        check(Stations.nearest(52.2625, 5.474).code.equals("nijkerk.nijkerkernauw"), "Nijkerk: meetpunt met verwachting");
        check(Stations.nearest(51.4446, 5.7, false).full(), "zonder kale meetpunten altijd een vol meetpunt");
        check(!Stations.nearest(51.4446, 5.7, true).full(), "met kale meetpunten mag een sluis bij Helmond");
        check(Stations.find("nijkerk.nuldernauw") != null && !Stations.find("nijkerk.nuldernauw").full(), "Nuldernauw alleen meting");
        check(Stations.find("ijmuiden.noordersluis.west").has(Stations.T), "noordersluis west is getijstation");
        check(Stations.ALL.length > 300, "aantal meetpunten");

        // Grenzen (vijf, met ondergrens) en schaal onder de grafiek
        check(Grenzen.of("hoekvanholland") != null && Grenzen.of("hoekvanholland")[0] == -92, "grenzen HvH verlaagd");
        check(Grenzen.of("bestaatniet") == null, "geen grenzen");
        check(Format.reach(-12f).equals("\u221212 uur"), "reach -12: " + Format.reach(-12f));
        check(Format.reach(36f).equals("+1,5 dag"), "reach 36: " + Format.reach(36f));
        check(Format.reach(48f).equals("+2 dagen"), "reach 48");
        check(Format.reach(24f).equals("+1 dag"), "reach 24");
        check(Format.reach(0.2f).equals("nu"), "reach nu");

        // Hoek van Holland met agger
        long now = WaterData.parseIsoTime("2026-12-02T14:43:17Z");
        WaterData d = load(fixtures, "hoekvanholland", now);
        check(d.lastMeasurement == -37, "laatste meting -37: " + d.lastMeasurement);
        check(d.ratePerHour() > 0, "stijgend");
        WaterData.Exceedance low = d.checkBelow(-45);
        check(low.expected && low.peak == -50, "verlaagd onder -45: piek " + low.peak);
        check(!d.checkBelow(-92).expected && !d.checkBelow(-92).active, "niet onder -92");
        WaterData.TideInfo ti = d.nextTides(now);
        System.out.println("  HvH: HW " + clock(ti.hw.time) + " " + ti.hw.value + "  LW " + clock(ti.lw.time) + " "
                + ti.lw.value + "  agger " + ti.agger + " " + clock(ti.lw2.time));
        check(ti.hw.valid && clock(ti.hw.time).equals("21:10") && ti.hw.value == 141, "HvH HW");
        check(ti.lw.valid && clock(ti.lw.time).equals("16:50") && ti.lw.value == -50, "HvH LW");
        check(ti.agger && ti.lw2.valid && clock(ti.lw2.time).equals("14:30"), "HvH agger");
        check(!new WaterData(now).nextTides(now).hw.valid, "leeg");

        // Dordrecht: rivier, vlakke bodem tijdens het zakken telt niet als laagwater
        now = WaterData.parseIsoTime("2026-12-02T15:24:04Z");
        d = load(fixtures, "dordrecht", now);
        ti = d.nextTides(now);
        System.out.println("  Dordrecht: HW " + clock(ti.hw.time) + " " + ti.hw.value + "  LW " + clock(ti.lw.time)
                + " " + ti.lw.value);
        check(ti.lw.valid && clock(ti.lw.time).equals("19:10") && ti.lw.value == 19, "Dordrecht LW");
        check(ti.hw.valid && clock(ti.hw.time).equals("23:10") && ti.hw.value == 92, "Dordrecht HW");
        check(!ti.agger, "Dordrecht geen agger");

        // Maan en zon
        long t = WaterData.parseIsoTime("2026-12-02T15:27:00Z");
        double ill = WaterData.moonIllumination(WaterData.moonPhase(t));
        check(ill > 0.345 && ill < 0.365, "maan 35%: " + ill);
        double p = WaterData.moonPhase(WaterData.parseIsoTime("2026-12-24T01:28:00Z"));
        check(p > 0.47 && p < 0.53, "volle maan");
        t = WaterData.parseIsoTime("2026-12-02T15:30:00Z");
        Astro.RiseSet sun = Astro.sun(t, 51.8133, 4.6901, NL), mn = Astro.moon(t, 51.8133, 4.6901, NL);
        System.out.println("  zon " + clock(sun.rise) + "-" + clock(sun.set) + "  maan " + clock(mn.rise) + "-"
                + clock(mn.set));
        check(clock(sun.rise).startsWith("08:2"), "zon op");
        check(clock(sun.set).startsWith("16:3"), "zon onder");
        check(clock(mn.rise).startsWith("01:0"), "maan op");
        check(clock(mn.set).startsWith("13:3"), "maan onder");
        check(Astro.phaseName(WaterData.moonPhase(t)).equals("Laatste kwartier"), "fasenaam");
        check(WaterData.springNeap(t) == -1, "doodtij");

        // Aanvraag
        String body = Rws.requestBody("hoekvanholland", WaterData.METING, 1796211600L, 1796215200L);
        check(body.contains("\"ProcesType\":\"meting\"") && body.contains("\"Code\":\"WATHTE\""), "aanvraag");

        System.out.println(failures == 0 ? "Alle tests geslaagd" : failures + " test(s) mislukt");
        System.exit(failures == 0 ? 0 : 1);
    }
}
