package io.github.docnl.waterstand;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.ColorMatrix;
import android.graphics.ColorMatrixColorFilter;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.RectF;
import android.os.Handler;
import android.os.Looper;
import android.util.LruCache;
import android.view.GestureDetector;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import android.view.View;

import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.HashSet;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Eenvoudige kaart om een meetpunt te kiezen, zonder Google-diensten: kaarttegels van
 * OpenStreetMap (© OpenStreetMap-bijdragers, ODbL), donker gemaakt. Schuif met een vinger,
 * knijp om te zoomen, dubbeltik om in te zoomen, tik op een stip om het meetpunt te kiezen.
 * Kleur: blauw = Nederland, oranje = Duitsland, geel = België, grijs = alleen een meting,
 * groen met witte rand = het meetpunt dat nu gekozen is.
 */
public final class StationMapView extends View {
    public interface Listener {
        void onStation(Stations.Station s);
    }

    static final String TILE_URL = "https://tile.openstreetmap.org/%d/%d/%d.png";
    static final String USER_AGENT = "Waterstand-Android (+https://github.com/doc-nl/waterstand)";
    private static final int TILE = 256;
    private static final double MIN_ZOOM = 5, MAX_ZOOM = 16;

    private static final LruCache<String, Bitmap> CACHE = new LruCache<String, Bitmap>(24 * 1024 * 1024) {
        @Override
        protected int sizeOf(String key, Bitmap b) {
            return b.getByteCount();
        }
    };
    private static final ExecutorService LOADER = Executors.newFixedThreadPool(3);
    private static final Set<String> PENDING = new HashSet<>();

    private final float dp;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Paint tilePaint = new Paint(Paint.FILTER_BITMAP_FLAG);
    private final Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint ring = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint attr = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint attrBg = new Paint();
    private final ScaleGestureDetector scaler;
    private final GestureDetector gestures;

    private Stations.Station[] stations = new Stations.Station[0];
    private Stations.Station selected;
    private Listener listener;
    private double zoom = 9;
    /** Midden in wereldpixels op zoom 0 (0..256). */
    private double cx, cy;

    public StationMapView(Context c) {
        super(c);
        dp = c.getResources().getDisplayMetrics().density;
        ColorMatrix m = new ColorMatrix();
        m.setSaturation(0.35f);
        ColorMatrix dim = new ColorMatrix(new float[] {
            0.55f, 0, 0, 0, 0,
            0, 0.55f, 0, 0, 0,
            0, 0, 0.6f, 0, 0,
            0, 0, 0, 1, 0});
        m.postConcat(dim);
        tilePaint.setColorFilter(new ColorMatrixColorFilter(m));
        ring.setStyle(Paint.Style.STROKE);
        ring.setStrokeWidth(2 * dp);
        attr.setColor(0xFFCCCCCC);
        attr.setTextSize(11 * dp);
        attrBg.setColor(0xAA000000);
        setBackgroundColor(Theme.BG);
        scaler = new ScaleGestureDetector(c, new ScaleGestureDetector.SimpleOnScaleGestureListener() {
            @Override
            public boolean onScale(ScaleGestureDetector d) {
                zoomAround(d.getFocusX(), d.getFocusY(), Math.log(d.getScaleFactor()) / Math.log(2));
                return true;
            }
        });
        gestures = new GestureDetector(c, new GestureDetector.SimpleOnGestureListener() {
            @Override
            public boolean onDown(MotionEvent e) {
                return true;
            }

            @Override
            public boolean onScroll(MotionEvent e1, MotionEvent e2, float dx, float dy) {
                double s = scale();
                cx += dx / s;
                cy += dy / s;
                clamp();
                invalidate();
                return true;
            }

            @Override
            public boolean onDoubleTap(MotionEvent e) {
                zoomAround(e.getX(), e.getY(), 1);
                return true;
            }

            @Override
            public boolean onSingleTapConfirmed(MotionEvent e) {
                Stations.Station s = hit(e.getX(), e.getY());
                if (s != null && listener != null) listener.onStation(s);
                return true;
            }
        });
    }

    public void setStations(Stations.Station[] list, Stations.Station sel) {
        stations = list;
        selected = sel;
        invalidate();
    }

    public void setListener(Listener l) {
        listener = l;
    }

    public void center(double lat, double lon, double z) {
        cx = worldX(lon);
        cy = worldY(lat);
        zoom = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, z));
        invalidate();
    }

    static double worldX(double lon) {
        return (lon + 180) / 360 * TILE;
    }

    static double worldY(double lat) {
        double r = Math.toRadians(lat);
        return (1 - Math.log(Math.tan(r) + 1 / Math.cos(r)) / Math.PI) / 2 * TILE;
    }

    private double scale() {
        return Math.pow(2, zoom);
    }

    private void clamp() {
        cx = Math.max(0, Math.min(TILE, cx));
        cy = Math.max(0, Math.min(TILE, cy));
    }

    private void zoomAround(float fx, float fy, double dz) {
        double nz = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, zoom + dz));
        double s = scale(), ns = Math.pow(2, nz);
        double wx = cx + (fx - getWidth() / 2.0) / s, wy = cy + (fy - getHeight() / 2.0) / s;
        zoom = nz;
        cx = wx - (fx - getWidth() / 2.0) / ns;
        cy = wy - (fy - getHeight() / 2.0) / ns;
        clamp();
        invalidate();
    }

    private float sx(double wx) {
        return (float) ((wx - cx) * scale() + getWidth() / 2.0);
    }

    private float sy(double wy) {
        return (float) ((wy - cy) * scale() + getHeight() / 2.0);
    }

    private Stations.Station hit(float x, float y) {
        Stations.Station best = null;
        double bestD = 24 * dp * 24 * dp;
        for (Stations.Station s : stations) {
            double dx = sx(worldX(s.lon)) - x, dy = sy(worldY(s.lat)) - y;
            double d = dx * dx + dy * dy;
            if (d < bestD) {
                bestD = d;
                best = s;
            }
        }
        return best;
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        scaler.onTouchEvent(e);
        if (!scaler.isInProgress()) gestures.onTouchEvent(e);
        return true;
    }

    @Override
    protected void onDraw(Canvas c) {
        int z = (int) Math.floor(zoom);
        double s = scale();
        double tileSize = TILE * s / Math.pow(2, z);
        int n = 1 << z;
        double left = cx * s - getWidth() / 2.0, top = cy * s - getHeight() / 2.0;
        int tx0 = (int) Math.floor(left / tileSize), ty0 = (int) Math.floor(top / tileSize);
        int tx1 = (int) Math.floor((left + getWidth()) / tileSize), ty1 = (int) Math.floor((top + getHeight()) / tileSize);
        RectF dst = new RectF();
        for (int ty = Math.max(0, ty0); ty <= Math.min(n - 1, ty1); ty++) {
            for (int tx = tx0; tx <= tx1; tx++) {
                int x = ((tx % n) + n) % n;
                dst.set((float) (tx * tileSize - left), (float) (ty * tileSize - top),
                        (float) ((tx + 1) * tileSize - left), (float) ((ty + 1) * tileSize - top));
                Bitmap b = tile(z, x, ty);
                if (b != null) {
                    c.drawBitmap(b, null, dst, tilePaint);
                } else {
                    // grover tegel als voorlopig beeld
                    Bitmap p = z > 0 ? CACHE.get((z - 1) + "/" + (x / 2) + "/" + (ty / 2)) : null;
                    if (p != null) {
                        int h = TILE / 2;
                        Rect src = new Rect((x % 2) * h, (ty % 2) * h, (x % 2) * h + h, (ty % 2) * h + h);
                        c.drawBitmap(p, src, dst, tilePaint);
                    }
                }
            }
        }
        // Stippen: eerst de kale, dan de volle, het gekozen meetpunt bovenop
        float r = (zoom < 8 ? 4 : 6) * dp;
        for (int pass = 0; pass < 2; pass++) {
            for (Stations.Station st : stations) {
                if (st == selected || st.full() != (pass == 1)) continue;
                float x = sx(worldX(st.lon)), y = sy(worldY(st.lat));
                if (x < -r || y < -r || x > getWidth() + r || y > getHeight() + r) continue;
                dot.setColor(!st.full() ? 0xFF8E8E93 : Stations.DE.equals(st.land) ? 0xFFFF9F0A
                        : Stations.BE.equals(st.land) ? 0xFFFFD60A : Theme.MEAS);
                c.drawCircle(x, y, r, dot);
                ring.setColor(0xFF000000);
                ring.setStrokeWidth(1 * dp);
                c.drawCircle(x, y, r, ring);
            }
        }
        if (selected != null) {
            float x = sx(worldX(selected.lon)), y = sy(worldY(selected.lat));
            dot.setColor(0xFF30D158);
            c.drawCircle(x, y, r * 1.6f, dot);
            ring.setColor(0xFFFFFFFF);
            ring.setStrokeWidth(2.5f * dp);
            c.drawCircle(x, y, r * 1.6f, ring);
        }
        String a = L.t("© OpenStreetMap-bijdragers");
        float w = attr.measureText(a);
        float right = getWidth() - getPaddingRight(), bottom = getHeight() - getPaddingBottom();
        c.drawRect(right - w - 12 * dp, bottom - 20 * dp, right, bottom, attrBg);
        c.drawText(a, right - w - 6 * dp, bottom - 6 * dp, attr);
    }

    private Bitmap tile(final int z, final int x, final int y) {
        final String key = z + "/" + x + "/" + y;
        Bitmap b = CACHE.get(key);
        if (b != null) return b;
        synchronized (PENDING) {
            if (PENDING.contains(key)) return null;
            PENDING.add(key);
        }
        LOADER.execute(new Runnable() {
            @Override
            public void run() {
                Bitmap bm = null;
                HttpURLConnection con = null;
                try {
                    con = (HttpURLConnection) new URL(String.format(java.util.Locale.ROOT, TILE_URL, z, x, y))
                            .openConnection();
                    con.setRequestProperty("User-Agent", USER_AGENT);
                    con.setConnectTimeout(15000);
                    con.setReadTimeout(20000);
                    con.setUseCaches(true);
                    if (con.getResponseCode() == 200) {
                        try (InputStream in = con.getInputStream()) {
                            bm = BitmapFactory.decodeStream(in);
                        }
                    }
                } catch (Exception ignored) {
                    // tegel blijft leeg; bij de volgende keer tekenen opnieuw proberen
                } finally {
                    if (con != null) con.disconnect();
                }
                if (bm != null) CACHE.put(key, bm);
                synchronized (PENDING) {
                    PENDING.remove(key);
                }
                if (bm != null) {
                    main.post(new Runnable() {
                        @Override
                        public void run() {
                            invalidate();
                        }
                    });
                }
            }
        });
        return null;
    }
}
