package androidx.test.platform.app;

/** Kale versie van AppComponentFactoryRegistry.kt: er wordt hier nooit een fabriek ingesteld. */
public final class AppComponentFactoryRegistry {
    private AppComponentFactoryRegistry() {}

    public static android.app.Application instantiateApplication(ClassLoader cl, String name) {
        return null;
    }

    public static android.app.Activity instantiateActivity(ClassLoader cl, String name, android.content.Intent i) {
        return null;
    }
}
