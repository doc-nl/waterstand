package io.github.docnl.waterstand;

import android.Manifest;
import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.job.JobInfo;
import android.app.job.JobParameters;
import android.app.job.JobScheduler;
import android.app.job.JobService;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.os.Build;

import java.util.ArrayList;
import java.util.Calendar;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Pushmelding (lokaal, zonder server) zodra de waterstand een alarmgrens passeert. Zelfde opzet
 * als Melding.swift/Meldingen.swift van de iOS-app.
 *
 * Na elk ophalen (in de app, of op de achtergrond via een JobScheduler-taak ongeveer elk half uur)
 * worden de overschrijdingen uit de verwachting van Rijkswaterstaat met een wekker op het juiste
 * tijdstip ingepland. Is de grens al gemeten of het moment al voorbij, dan komt de melding meteen.
 * Elke periode voorbij een grens wordt één keer gemeld, voor het meetpunt dat de app het laatst toonde.
 */
final class Melding {
    private Melding() {
    }

    static final String PREF_AAN = "melding", PREF_VOORAF = "meldingVooraf", PREF_CODE = "meldingCode";
    /** Minuten van tevoren (0 = op het moment van overschrijden). */
    static final int[] VOORAF = {0, 30, 60, 120, 180};
    private static final String KANAAL = "grens";
    private static final int MAX_GEPLAND = 20, JOB_ID = 4242;
    /** Hoe ver een gemelde periode mag verschuiven (de verwachting verandert) en toch dezelfde blijft. */
    static final long MARGE = 3600;

    // ---- Logica (zonder Android, ook op de pc te testen) ------------------------------------

    /** Een grens. cls = klasse van Rijkswaterstaat (0..3), of -1 voor een eigen grens of de ondergrens. */
    static final class Grens {
        final int level, cls;
        final boolean low;

        Grens(int level, boolean low, int cls) {
            this.level = level;
            this.low = low;
            this.cls = cls;
        }

        boolean voorbij(int v) {
            return low ? v <= level : v >= level;
        }

        String sleutel(String code) {
            return code + "|" + (low ? "o" : "b") + "|" + level;
        }
    }

    /** Een periode waarin de waterstand voorbij een grens is (of verwacht wordt). */
    static final class Gebeurtenis {
        Grens grens;
        long start, eind, piekTijd, metingTijd;
        int piek, meting = WaterData.NO_VALUE;
        boolean gemeten;
    }

    /** Grenzen bij een alarmstand (warn: 0 = uit, -1 = Rijkswaterstaat, anders eigen niveau). */
    static List<Grens> grenzen(int warn, String code) {
        List<Grens> out = new ArrayList<>();
        if (warn == MainActivity.WARN_OFF) return out;
        if (warn != MainActivity.WARN_RWS) {
            out.add(new Grens(warn, false, -1));
            return out;
        }
        int[] g = Grenzen.of(code);
        if (g == null || g.length != 5) return out;
        for (int k = 0; k < 4; ++k) if (g[k + 1] != Grenzen.NONE) out.add(new Grens(g[k + 1], false, k));
        if (g[0] != Grenzen.NONE) out.add(new Grens(g[0], true, -1));
        return out;
    }

    /** Alle perioden voorbij een grens, vanaf de laatste meting tot het einde van de verwachting. */
    static List<Gebeurtenis> gebeurtenissen(WaterData d, List<Grens> grenzen) {
        List<Gebeurtenis> out = new ArrayList<>();
        if (!d.valid) return out;
        boolean heeftMeting = d.lastMeasurement != WaterData.NO_VALUE;
        int start = heeftMeting
                ? (int) ((d.lastMeasurementTime - d.gridStart + WaterData.SLOT_SECONDS / 2) / WaterData.SLOT_SECONDS)
                : WaterData.NOW_SLOT;
        if (start < 0) start = 0;
        for (Grens g : grenzen) {
            Gebeurtenis e = null;
            if (heeftMeting && g.voorbij(d.lastMeasurement)) {
                e = new Gebeurtenis();
                e.grens = g;
                e.gemeten = true;
                e.meting = d.lastMeasurement;
                e.metingTijd = d.lastMeasurementTime;
                e.start = e.eind = e.piekTijd = d.lastMeasurementTime;
                e.piek = d.lastMeasurement;
                // Terug in de metingen naar het begin van deze periode (gaten overslaan)
                for (int i = Math.min(start, WaterData.GRID_SLOTS - 1); i >= 0; --i) {
                    int v = d.values[WaterData.METING][i];
                    if (v == WaterData.NO_VALUE) continue;
                    if (!g.voorbij(v)) break;
                    e.start = Math.min(e.start, d.timeOf(i));
                }
            }
            // De verwachting pas na de laatste meting: daarvoor weten we wat er echt gemeten is
            for (int i = heeftMeting ? start + 1 : start; i < WaterData.GRID_SLOTS; ++i) {
                int v = d.values[WaterData.VERWACHTING][i];
                if (v == WaterData.NO_VALUE) continue;
                long t = d.timeOf(i);
                if (g.voorbij(v)) {
                    if (e == null) {
                        e = new Gebeurtenis();
                        e.grens = g;
                        e.start = t;
                        e.piek = v;
                        e.piekTijd = t;
                    }
                    e.eind = t;
                    if (g.low ? v < e.piek : v > e.piek) {
                        e.piek = v;
                        e.piekTijd = t;
                    }
                } else if (e != null && t > e.start) {
                    out.add(e);
                    e = null;
                }
            }
            if (e != null) out.add(e);
        }
        Collections.sort(out, new Comparator<Gebeurtenis>() {
            @Override
            public int compare(Gebeurtenis a, Gebeurtenis b) {
                return Long.compare(a.start, b.start);
            }
        });
        return out;
    }

    /** Is deze periode al gemeld? gedaan = laatst bekende moment van de gemelde periode bij die grens. */
    static boolean alGemeld(Gebeurtenis e, Long gedaan) {
        return gedaan != null && gedaan >= e.start - MARGE && gedaan <= e.eind + MARGE;
    }

    static String naam(Grens g) {
        if (g.low) return L.t("Verlaagde waterstand");
        switch (g.cls) {
            case 0: return L.t("Licht verhoogd");
            case 1: return L.t("Verhoogde waterstand");
            case 2: return L.t("Hoogwater");
            case 3: return L.t("Extreem hoogwater");
            default: return L.t("Eigen grens");
        }
    }

    /** Tijd, met dag als het niet vandaag is ("za 14:20"). */
    static String dagKlok(long t, long nu) {
        Calendar a = Calendar.getInstance(), b = Calendar.getInstance();
        a.setTimeInMillis(t * 1000L);
        b.setTimeInMillis(nu * 1000L);
        String klok = Format.clock(t);
        if (a.get(Calendar.YEAR) == b.get(Calendar.YEAR) && a.get(Calendar.DAY_OF_YEAR) == b.get(Calendar.DAY_OF_YEAR)) {
            return klok;
        }
        return Format.days()[a.get(Calendar.DAY_OF_WEEK) - 1] + " " + klok;
    }

    /** Titel en tekst. verschuif telt op bij getoonde waarden (ALAT); nu = moment van verschijnen. */
    static String[] tekst(Gebeurtenis e, String meetpunt, String eenheid, int verschuif, long nu) {
        String grens = e.grens.low ? L.t("onder {0}", w(e.grens.level, verschuif, eenheid))
                : L.t("boven {0}", w(e.grens.level, verschuif, eenheid));
        StringBuilder sb = new StringBuilder();
        if (e.gemeten) {
            sb.append(L.t("Gemeten {0} om {1}, {2}.", w(e.meting, verschuif, eenheid), Format.clock(e.metingTijd), grens));
        } else if (e.start <= nu + 300) {
            sb.append(L.t("Verwachting: nu {0}.", grens));
        } else {
            sb.append(L.t("Verwacht om {0}: {1}.", dagKlok(e.start, nu), grens));
        }
        // Hoogste/laagste alleen als dat nog komt
        if (e.piekTijd > Math.max(nu, e.metingTijd)) {
            String p = w(e.piek, verschuif, eenheid), pt = dagKlok(e.piekTijd, nu);
            sb.append(' ').append(e.grens.low ? L.t("Laagste {0} om {1}.", p, pt) : L.t("Hoogste {0} om {1}.", p, pt));
        }
        return new String[] {meetpunt + ": " + naam(e.grens), sb.toString()};
    }

    private static String w(int v, int verschuif, String eenheid) {
        return Format.signed(v + verschuif) + " " + eenheid;
    }

    // ---- Instellingen ---------------------------------------------------------------------

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("waterstand", Context.MODE_PRIVATE);
    }

    private static SharedPreferences staat(Context c) {
        return c.getSharedPreferences("melding", Context.MODE_PRIVATE);
    }

    static boolean aan(Context c) {
        return prefs(c).getBoolean(PREF_AAN, false);
    }

    static int vooraf(Context c) {
        int v = prefs(c).getInt(PREF_VOORAF, 0);
        for (int s : VOORAF) if (s == v) return v;
        return 0;
    }

    /** Mag de app meldingen tonen (toestemming vanaf Android 13, en niet uitgezet)? */
    static boolean toegestaan(Context c) {
        if (Build.VERSION.SDK_INT >= 33
                && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            return false;
        }
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        return nm != null && nm.areNotificationsEnabled();
    }

    /** Aan of uit (de toestemming vraagt de app zelf). */
    static void zet(Context c, boolean aan) {
        prefs(c).edit().putBoolean(PREF_AAN, aan).apply();
        if (aan) {
            planAchtergrond(c);
        } else {
            JobScheduler js = (JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE);
            if (js != null) js.cancel(JOB_ID);
            wisGepland(c);
        }
    }

    // ---- Plannen --------------------------------------------------------------------------

    /** Na nieuwe gegevens: meldingen voor dit meetpunt opnieuw inplannen. Niet op de hoofdthread. */
    static synchronized void plan(Context c, WaterData d, Stations.Station st) {
        if (st == null || d == null) return;
        SharedPreferences p = prefs(c);
        p.edit().putString(PREF_CODE, st.code).apply();
        wisGepland(c);
        List<Grens> grenzen = aan(c) ? grenzen(p.getInt("warn", MainActivity.WARN_RWS), st.code)
                : new ArrayList<Grens>();
        if (grenzen.isEmpty() || !toegestaan(c)) return;
        kanaal(c);

        long nu = System.currentTimeMillis() / 1000L;
        SharedPreferences s = staat(c);
        Map<String, Long> gedaan = new HashMap<>();
        for (Map.Entry<String, ?> en : s.getAll().entrySet()) {
            if (en.getKey().startsWith("g:") && en.getValue() instanceof Long) {
                gedaan.put(en.getKey().substring(2), (Long) en.getValue());
            }
        }
        // Wat vorige keer was ingepland en intussen is verschenen, telt als gemeld ("sleutel,begin,moment;...")
        for (String r : s.getString("gepland", "").split(";")) {
            String[] f = r.split(",");
            if (f.length != 3) continue;
            try {
                long begin = Long.parseLong(f[1]), moment = Long.parseLong(f[2]);
                Long g = gedaan.get(f[0]);
                if (moment <= nu && (g == null || g < begin)) gedaan.put(f[0], begin);
            } catch (NumberFormatException ignored) {
                // oud formaat
            }
        }
        StringBuilder gepland = new StringBuilder();

        int alat = p.getBoolean("alat", false) ? Alat.offset(st) : Alat.NONE;
        String eenheid = alat != Alat.NONE ? "cm ALAT" : st.eenheid();
        int verschuif = alat != Alat.NONE ? alat : 0;
        long lead = vooraf(c) * 60L;
        int aantal = 0;
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);

        for (Gebeurtenis e : gebeurtenissen(d, grenzen)) {
            String k = e.grens.sleutel(st.code);
            Long g = gedaan.get(k);
            if (alGemeld(e, g)) {
                // Lopende periode: bijhouden tot waar hij al gemeld is
                if (e.start <= nu) gedaan.put(k, Math.max(g, Math.min(e.eind, nu)));
                continue;
            }
            long moment = e.gemeten ? nu : e.start - lead;
            String[] t = tekst(e, st.naam, eenheid, verschuif, Math.max(nu, moment));
            int id = (k + "|" + e.start).hashCode();
            if (moment <= nu + 5) {
                if (nm != null) nm.notify(id, bouw(c, t[0], t[1], st.code));
                gedaan.put(k, Math.max(e.start, Math.min(e.eind, nu)));
            } else if (aantal < MAX_GEPLAND && am != null) {
                Intent i = new Intent(c, Toon.class);
                i.setAction("io.github.docnl.waterstand.MELDING");
                i.putExtra("id", id).putExtra("titel", t[0]).putExtra("tekst", t[1]).putExtra("code", st.code);
                PendingIntent pi = PendingIntent.getBroadcast(c, aantal, i,
                        PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, moment * 1000L, pi);
                gepland.append(k).append(',').append(e.start).append(',').append(moment).append(';');
                ++aantal;
            }
        }
        SharedPreferences.Editor ed = s.edit().clear();
        for (Map.Entry<String, Long> en : gedaan.entrySet()) {
            if (en.getValue() > nu - 2 * 86400) ed.putLong("g:" + en.getKey(), en.getValue());
        }
        ed.putString("gepland", gepland.toString()).putInt("aantal", aantal).apply();
    }

    /** Ingeplande wekkers van meldingen weghalen. */
    private static void wisGepland(Context c) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        if (am == null) return;
        for (int n = 0; n < MAX_GEPLAND; ++n) {
            Intent i = new Intent(c, Toon.class);
            i.setAction("io.github.docnl.waterstand.MELDING");
            PendingIntent pi = PendingIntent.getBroadcast(c, n, i, PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
            if (pi != null) {
                am.cancel(pi);
                pi.cancel();
            }
        }
    }

    private static void kanaal(Context c) {
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null || nm.getNotificationChannel(KANAAL) != null) return;
        NotificationChannel ch = new NotificationChannel(KANAAL, L.t("Melding bij grens"), NotificationManager.IMPORTANCE_HIGH);
        nm.createNotificationChannel(ch);
    }

    private static Notification bouw(Context c, String titel, String tekst, String code) {
        kanaal(c);
        Intent open = new Intent(c, MainActivity.class);
        open.setAction("io.github.docnl.waterstand.MELDING_OPEN");
        open.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent pi = PendingIntent.getActivity(c, 0, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        return new Notification.Builder(c, KANAAL)
                .setSmallIcon(R.drawable.ic_melding)
                .setContentTitle(titel)
                .setContentText(tekst)
                .setStyle(new Notification.BigTextStyle().bigText(tekst))
                .setContentIntent(pi)
                .setAutoCancel(true)
                .setCategory(Notification.CATEGORY_REMINDER)
                .setGroup(code)
                .build();
    }

    /** Een ingeplande melding verschijnt. */
    public static final class Toon extends BroadcastReceiver {
        @Override
        public void onReceive(Context c, Intent i) {
            if (!aan(c) || !toegestaan(c)) return;
            NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
            if (nm == null) return;
            String titel = i.getStringExtra("titel"), tekst = i.getStringExtra("tekst"), code = i.getStringExtra("code");
            if (titel == null || tekst == null) return;
            nm.notify(i.getIntExtra("id", 0), bouw(c, titel, tekst, code != null ? code : ""));
        }
    }

    // ---- Achtergrond ----------------------------------------------------------------------

    /** Taak ongeveer elk half uur (met netwerk) die de gegevens ververst; blijft na herstarten staan. */
    static void planAchtergrond(Context c) {
        if (!aan(c)) return;
        JobScheduler js = (JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE);
        if (js == null || js.getPendingJob(JOB_ID) != null) return;
        js.schedule(new JobInfo.Builder(JOB_ID, new ComponentName(c, Job.class))
                .setPeriodic(30 * 60 * 1000L)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPersisted(true)
                .build());
    }

    /** Gegevens van het gevolgde meetpunt verversen en opnieuw plannen. Niet op de hoofdthread. */
    static void achtergrond(Context c) {
        if (!aan(c)) return;
        WaterWidget.init(c);
        String code = prefs(c).getString(PREF_CODE, "");
        Stations.Station st = Stations.find(code);
        if (st == null) return;
        long nu = System.currentTimeMillis() / 1000L;
        WaterData vorige = Cache.load(code, nu);
        try {
            WaterData d = vorige != null && Rws.canUpdate(vorige, nu) ? Rws.update(st, vorige, nu)
                    : Rws.fetchWithFallback(st, false, Double.NaN, Double.NaN, nu, vorige).data;
            Cache.save(new Cache.Snapshot(d, code));
            plan(c, d, st);
        } catch (Exception e) {
            if (vorige != null) plan(c, vorige, st);
        }
    }

    public static final class Job extends JobService {
        @Override
        public boolean onStartJob(final JobParameters params) {
            final Context app = getApplicationContext();
            new Thread(new Runnable() {
                @Override
                public void run() {
                    try {
                        achtergrond(app);
                    } finally {
                        jobFinished(params, false);
                    }
                }
            }, "melding").start();
            return true;
        }

        @Override
        public boolean onStopJob(JobParameters params) {
            return true;
        }
    }
}
