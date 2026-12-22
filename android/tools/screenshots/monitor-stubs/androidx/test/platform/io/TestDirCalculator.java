package androidx.test.platform.io;

import java.io.File;

/** Kale versie van TestDirCalculator.kt: tijdelijke map. */
public class TestDirCalculator {
    public File getOutputDir() {
        return new File(System.getProperty("java.io.tmpdir"), "test-uit");
    }

    public File getInputDir() {
        return new File(System.getProperty("java.io.tmpdir"), "test-in");
    }
}
