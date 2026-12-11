package io.github.docnl.waterstand;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.util.Arrays;
import java.util.Comparator;

/**
 * Laatst opgehaalde gegevens per meetpunt op schijf, zodat de grafiek bij het starten van de app
 * of bij vegen naar een ander meetpunt meteen staat; daarna wordt alleen het nieuwe stuk opgehaald.
 * Alleen getallen (geen ruwe antwoorden), in de eigen cachemap van de app. Een beschadigd of
 * onbekend bestand wordt stil weggegooid. Zelfde regels als Cache.swift van de iOS-app.
 */
public final class Cache {
    /** Ouder dan dit wordt niet meer getoond. */
    static final long MAX_AGE_SECONDS = 24 * 3600;
    /** Zoveel meetpunten worden bewaard; de oudste gaan eruit. */
    static final int MAX_FILES = 30;
    static final int FORMAT_VERSION = 1;
    private static final int MAGIC = 0x57535443;  // "WSTC"

    /** Map voor de bestanden; zet de app bij het starten (getCacheDir()/waterdata). */
    static File dir;

    private Cache() {}

    /** Bestandsnaam voor een meetpuntcode; null bij een code met vreemde tekens. */
    static String fileName(String code) {
        if (code == null || code.isEmpty() || code.length() > 100 || code.startsWith(".")) return null;
        for (int i = 0; i < code.length(); ++i) {
            char c = code.charAt(i);
            boolean ok = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
                    || c == '.' || c == '-' || c == '_';
            if (!ok) return null;
        }
        return code + ".bin";
    }

    /** Gegevens van een meetpunt op een raster rond `now`, of null (geen, te oud of beschadigd). */
    public static WaterData load(String code, long now) {
        String name = fileName(code);
        if (dir == null || name == null) return null;
        File f = new File(dir, name);
        if (!f.isFile()) return null;
        try (DataInputStream in = new DataInputStream(new BufferedInputStream(new FileInputStream(f)))) {
            WaterData d = read(in, code, now);
            if (d == null) f.delete();
            return d;
        } catch (IOException | RuntimeException e) {
            f.delete();  // beschadigd of ander formaat
            return null;
        }
    }

    static WaterData read(DataInputStream in, String code, long now) throws IOException {
        if (in.readInt() != MAGIC || in.readInt() != FORMAT_VERSION) return null;
        if (!code.equals(in.readUTF())) return null;
        String astroFrom = in.readUTF();
        long gridStart = in.readLong(), fetchedAt = in.readLong(), fullFetchAt = in.readLong();
        int slotSeconds = in.readInt(), gridSlots = in.readInt(), series = in.readInt();
        if (slotSeconds != WaterData.SLOT_SECONDS || gridSlots != WaterData.GRID_SLOTS
                || series != WaterData.SERIES_COUNT || gridStart % WaterData.SLOT_SECONDS != 0) return null;
        if (now - fetchedAt >= MAX_AGE_SECONDS || fetchedAt > now + 600) return null;
        WaterData old = new WaterData(gridStart + (long) WaterData.NOW_SLOT * WaterData.SLOT_SECONDS);
        for (int s = 0; s < series; ++s) {
            for (int i = 0; i < gridSlots; ++i) {
                int v = in.readInt();
                if (v != WaterData.NO_VALUE) old.put(s, old.timeOf(i), v);
            }
        }
        if (!old.hasSeries(WaterData.METING) && !old.hasSeries(WaterData.VERWACHTING)) return null;
        old.astroFrom = astroFrom.isEmpty() ? null : Stations.find(astroFrom);
        old.fullFetchAt = fullFetchAt;
        old.fetchedAt = fetchedAt;
        old.valid = true;
        return WaterData.rebase(old, now);
    }

    /** Kopie van de getallen, te maken op de hoofdthread en daarna op de achtergrond te schrijven. */
    static final class Snapshot {
        final String code, astroFrom;
        final long gridStart, fetchedAt, fullFetchAt;
        final int[][] values;

        Snapshot(WaterData d, String code) {
            this.code = code;
            this.astroFrom = d.astroFrom != null ? d.astroFrom.code : "";
            this.gridStart = d.gridStart;
            this.fetchedAt = d.fetchedAt;
            this.fullFetchAt = d.fullFetchAt;
            this.values = new int[WaterData.SERIES_COUNT][];
            for (int s = 0; s < WaterData.SERIES_COUNT; ++s) values[s] = d.values[s].clone();
        }
    }

    static void write(Snapshot s, DataOutputStream out) throws IOException {
        out.writeInt(MAGIC);
        out.writeInt(FORMAT_VERSION);
        out.writeUTF(s.code);
        out.writeUTF(s.astroFrom);
        out.writeLong(s.gridStart);
        out.writeLong(s.fetchedAt);
        out.writeLong(s.fullFetchAt);
        out.writeInt(WaterData.SLOT_SECONDS);
        out.writeInt(WaterData.GRID_SLOTS);
        out.writeInt(WaterData.SERIES_COUNT);
        for (int[] series : s.values) for (int v : series) out.writeInt(v);
    }

    /** Schrijft (atomair, via een tijdelijk bestand) op de thread van de aanroeper. */
    public static void save(Snapshot s) {
        String name = fileName(s.code);
        if (dir == null || name == null) return;
        if (!dir.isDirectory() && !dir.mkdirs()) return;
        File tmp = new File(dir, name + ".tmp");
        try (DataOutputStream out = new DataOutputStream(new BufferedOutputStream(new FileOutputStream(tmp)))) {
            write(s, out);
        } catch (IOException e) {
            tmp.delete();
            return;
        }
        if (!tmp.renameTo(new File(dir, name))) tmp.delete();
        prune(dir);
    }

    /** Houdt alleen de {@value #MAX_FILES} meest recente bestanden in een map. */
    static void prune(File d) {
        File[] files = d.listFiles();
        if (files == null || files.length <= MAX_FILES) return;
        Arrays.sort(files, new Comparator<File>() {
            @Override
            public int compare(File a, File b) {
                return Long.compare(b.lastModified(), a.lastModified());
            }
        });
        for (int i = MAX_FILES; i < files.length; ++i) files[i].delete();
    }
}
