package io.github.docnl.waterstand;

import android.content.Context;
import android.content.Intent;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.style.ForegroundColorSpan;
import android.text.style.StyleSpan;
import android.text.style.UnderlineSpan;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * Informatiepagina: korte handleiding van de app en uitleg over het getij (eb en vloed, springtij
 * en doodtij, meting/verwachting/astronomisch, opzet, rivierafvoer en de agger). Zelfde teksten
 * als InfoView.swift van de iOS-app, met de bediening van Android.
 */
final class InfoView extends LinearLayout {
    static final int HANDLEIDING = 0, GETIJ = 1;

    private final float dp;
    private final LinearLayout body;
    private final TextView[] tabs = new TextView[2];
    private final boolean planner;

    InfoView(Context c, int start, boolean planner) {
        super(c);
        this.planner = planner;
        dp = c.getResources().getDisplayMetrics().density;
        setOrientation(VERTICAL);
        setPadding(px(20), px(8), px(20), px(16));

        LinearLayout seg = new LinearLayout(c);
        seg.setGravity(Gravity.CENTER);
        String[] names = {L.t("Handleiding"), L.t("Over het getij")};
        for (int i = 0; i < 2; ++i) {
            final int k = i;
            TextView t = new TextView(c);
            t.setText(names[i]);
            t.setGravity(Gravity.CENTER);
            t.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
            t.setPadding(px(8), px(8), px(8), px(8));
            t.setOnClickListener(new OnClickListener() {
                @Override
                public void onClick(View v) {
                    show(k);
                }
            });
            tabs[i] = t;
            seg.addView(t, new LayoutParams(0, -2, 1f));
        }
        addView(seg, new LayoutParams(-1, -2));
        body = new LinearLayout(c);
        body.setOrientation(VERTICAL);
        addView(body, new LayoutParams(-1, -2));
        show(start);
    }

    private int px(float d) {
        return Math.round(d * dp);
    }

    private void show(int tab) {
        for (int i = 0; i < 2; ++i) {
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(px(10));
            bg.setColor(i == tab ? Theme.DONE : Theme.BTN);
            Theme.rand(bg, i == tab, dp);
            tabs[i].setSelected(i == tab);
            tabs[i].setBackground(bg);
            tabs[i].setTextColor(i == tab ? Theme.TEXT : Theme.STN);
            ((LayoutParams) tabs[i].getLayoutParams()).setMargins(px(3), 0, px(3), 0);
        }
        body.removeAllViews();
        if (tab == HANDLEIDING) handleiding();
        else getij();
    }

    // ---- Handleiding ------------------------------------------------------------------

    private void handleiding() {
        section(L.t("Het hoofdscherm"));
        para(L.t("Bovenaan staat het meetpunt, standaard het dichtstbijzijnde meetpunt van Rijkswaterstaat met een meting. Daaronder de tijd van de laatste meting en, als een grens overschreden wordt, de melding."));
        para(L.t("Het grote getal is de laatst gemeten waterstand in cm ten opzichte van NAP, met een pijl die laat zien of het water stijgt of daalt. Bij Belgische punten is het cm TAW, bij Duitse de stand op de peilschaal (cm pegel), op zee cm MSL."));
        para(L.t("Onder de grafiek staan het volgende hoog- en laagwater (HW en LW), met de dag ervoor als het niet vandaag is (\"za 02:20\"), en bij een agger ook het tweede laagwater. Daaronder, als je dat aan hebt staan, de watertemperatuur, de wind bij het meetpunt en de afvoer van Rijn en Maas."));
        para(L.t("De wind staat er als richting en windkracht in Beaufort, met een pijl waar de wind heen waait (zoals op een weerkaart). Zijn de stoten minstens 2 Beaufort harder, dan staan die erbij. Het is de verwachting van het weermodel voor de plek van het meetpunt (Open-Meteo), geen meting."));
        section(L.t("De lijnen in de grafiek"));
        legend(Theme.MEAS, Theme.VOL, L.t("Gemeten"), L.t("wat het water werkelijk deed."));
        legend(Theme.FCST, Theme.DUN, L.t("Verwacht"), L.t("de verwachting van Rijkswaterstaat, met wind, luchtdruk en rivierafvoer erin."));
        legend(Theme.ASTRO, Theme.STIPPELS, L.t("Astronomisch"), L.t("het getij alleen door maan en zon, zonder weer."));
        para(L.t("De legenda boven de grafiek geeft de waarden op hetzelfde moment als het grote getal. \"Opzet\" is het verschil tussen gemeten en astronomisch: hoeveel het weer en de rivier het water op- of neerduwen."));
        section(L.t("Bediening"));
        bullet(L.t("Tik in de grafiek op een tijdstip, of sleep er met één vinger naartoe. Het grote getal en de legenda lopen mee, in de kleur van de lijn."));
        bullet(L.t("Knijp met twee vingers om in of uit te zoomen, tot 48 uur terug en 48 uur vooruit. Beweeg twee vingers samen opzij om te schuiven."));
        bullet(L.t("Dubbeltik op de grafiek of tik op ↺ Nu om terug te gaan naar nu. Lang drukken op de grafiek opent de instellingen."));
        bullet(L.t("Veeg over de naam of het grote getal naar links voor het volgende meetpunt (verder weg), naar rechts voor het vorige."));
        bullet(L.t("Tik op een lange naam om hem door te laten schuiven. Houd de naam ingedrukt, of tik op de regel eronder, om een meetpunt te kiezen."));
        bullet(L.t("Tik op de maan voor zon en maan: op- en ondergang, schemering, de getijklok, het getijverschil van vandaag en de komende vier weken, en wanneer het springtij en doodtij is."));
        bullet(L.t("Tik op de regel met temperatuur, wind en afvoer voor de details, met de wind voor de komende uren."));
        bullet(L.t("Sluit een scherm met het kruisje rechtsboven of met het terug-gebaar."));
        section(L.t("Toegankelijkheid"));
        bullet(L.t("TalkBack leest het grote getal, hoog- en laagwater en de grafiek voor. Op de grafiek veeg je omhoog of omlaag om door de tijd te gaan; in het menu Acties zoom je in of uit, schuif je eerder of later, of ga je terug naar nu."));
        bullet(L.t("Op de naam en het grote getal staan Volgend meetpunt en Vorig meetpunt in het menu Acties, in plaats van vegen."));
        bullet(L.t("De lijnen verschillen ook zonder kleur: gemeten is een dikke lijn, verwacht een dunne en astronomisch een gestreepte."));
        bullet(L.t("Staan animaties in Android uit, dan schuift er niets: een lange naam staat op twee regels en de grafiek springt meteen naar de nieuwe schaal."));
        bullet(L.t("Met een toetsenbord verzet je de lijn in de grafiek met pijl links en rechts."));
        bullet(L.t("De tekst volgt de lettergrootte van je telefoon."));
        section(L.t("Meetpunt kiezen"));
        para(L.t("In de lijst kun je zoeken en sorteren op naam of afstand. Met Kaart kies je een meetpunt op de kaart: tik op een stip. Met Lijst linksboven ga je terug naar de lijst; de app onthoudt wat je het laatst gebruikte. Kies je zelf een meetpunt, dan blijft dat staan; kies \"automatisch\" (of het locatiepijltje op de kaart) om weer het dichtstbijzijnde te volgen."));
        para(L.t("In de instellingen zet je België en Duitsland aan of uit, en de meetpunten die alleen een meting hebben (meren, kanalen, sluizen)."));
        section(L.t("Knoppen onderaan"));
        bullet("↻ " + L.t("Verversen. De app ververst ook vanzelf als hij open staat."));
        if (planner) bullet("⛵ " + L.t("Stromingplanner (test): de beste vertrektijd tussen Dordrecht en de Kil, met stroom, wind, donker en de Prins Hendrikbrug."));
        bullet("📅 " + L.t("Getijkalender: hoog- en laagwater op elke dag die je kiest."));
        bullet("ⓘ " + L.t("Deze informatie."));
        bullet("⚙ " + L.t("Instellingen."));
        section(L.t("Getijkalender"));
        para(L.t("Met de kalenderknop onderaan, of vanaf het maanscherm, open je de getijkalender van je meetpunt. Per dag zie je laagwater links en hoogwater rechts, met tijd en hoogte, een staafje voor het getijverschil, de maanfasen en S voor springtij en D voor doodtij (hoe die bepaald worden staat bij Over het getij)."));
        bullet(L.t("Tik bovenin op de maand om een datum te kiezen. Veeg over de kalender, of tik op de pijltjes, voor de vorige of volgende maand."));
        bullet(L.t("Tik op de naam van het meetpunt om in de kalender een ander meetpunt te kiezen. De gekozen datum blijft staan, en de app schakelt ook naar dat meetpunt."));
        bullet(L.t("Tik op een dag voor de dagkaart met hoog- en laagwater en het getijverschil."));
        bullet(L.t("Met Dag bekijken zie je de getijlijn van die dag en zon en maan op en onder. Veeg of tik op de pijltjes voor de vorige of volgende dag."));
        para(L.t("De kalender toont het astronomisch getij van Rijkswaterstaat, nu tot en met eind 2027: alleen de invloed van zon en maan. Wind en rivierafvoer kunnen de echte waterstand tientallen centimeters hoger of lager maken."));
        if (planner) {
            section(L.t("Stromingplanner (test)"));
            para(L.t("Met het bootje onderaan reken je uit wanneer je het best vaart tussen de Prins Clausbrug (Wantij) in Dordrecht en de Kilmonding bij Bruggehof, met de stroming mee."));
            bullet(L.t("Kies de richting (naar de Kil of naar Dordrecht) en of je wilt vertrekken of op een bepaalde tijd wilt aankomen."));
            bullet(L.t("In de instellingen van de planner stel je je snelheid door het water in (km/u of knopen) en de hoogte van je boot boven water, voor de Prins Hendrikbrug."));
            bullet(L.t("De planner rekent met de stroomverwachting van Rijkswaterstaat, de wind, het donker en de bedieningstijden en doorvaarthoogte van de brug. Groen is goed, oranje matig, rood raadt hij af."));
            para(L.t("Het is nog een testfunctie: de uitkomst is een hulpmiddel, kijk altijd zelf goed uit."));
        }
        section(L.t("Instellingen"));
        bullet(L.t("Uren terug en vooruit: hoe ver de grafiek kijkt als je hem opent."));
        bullet(L.t("Alarm: Uit, RWS (de grenzen van Rijkswaterstaat voor dit meetpunt: verlaagd, licht verhoogd, verhoogd, hoogwater en extreem) of Eigen (één grens die je zelf kiest). Voorbij een grens kleurt het vlak tussen lijn en grens."));
        bullet(L.t("Hoogte t.o.v. ALAT: bij meetpunten aan zee, in de Wadden, Zeeland, de Nieuwe Waterweg en op de rivieren tot Dordrecht en Schoonhoven de waterstand boven ALAT, het vlak van de zeekaart, in plaats van NAP. Vul je de kaartdiepte van je plek in, dan zie je onder de grafiek de echte waterdiepte. Het geldt ook in de getijkalender en de widgets. De omrekening (van de Dienst der Hydrografie) is tot op ongeveer 30 cm nauwkeurig: houd altijd marge."));
        bullet(L.t("Melding bij grens: een pushmelding als het water een grens passeert, eventueel tot 3 uur van tevoren (zie hieronder)."));
        bullet(L.t("Watertemperatuur, Rivierafvoer en Wind: elk apart aan of uit in de regel onder hoog- en laagwater."));
        bullet(L.t("Nachtmodus: rood en gedimd, altijd of alleen als je telefoon op donker staat."));
        bullet(L.t("Scherm aan laten: handig als waterstandsklok aan de lader."));
        bullet(L.t("Taal: Auto volgt de taal van je telefoon; of kies zelf Nederlands of Engels."));
        bullet(L.t("Wat is er nieuw: per versie wat er veranderd is."));
        section(L.t("Melding bij grens"));
        para(L.t("Zet bij een alarm (RWS of Eigen) Melding bij grens aan en je krijgt een pushmelding zodra de meting of de verwachting van Rijkswaterstaat voorbij een grens gaat, ook als de app dicht is. Met Van tevoren komt de melding tot 3 uur eerder. Elke keer dat het water een grens passeert krijg je één melding, voor het meetpunt dat de app het laatst toonde."));
        para(L.t("Er is geen server: de app plant de meldingen zelf in op basis van de laatst opgehaalde verwachting, en ververst die af en toe op de achtergrond. Hoe vaak bepaalt je telefoon zelf; heb je de app lang niet geopend of in de batterijbesparing, dan kan een melding te laat komen of op een oudere verwachting zijn gebaseerd. Vertrouw er dus niet blind op."));
        if (MainActivity.WIDGETS) section(L.t("Widgets"));
        if (MainActivity.WIDGETS) para(L.t("Zet de waterstand op je beginscherm: houd het beginscherm ingedrukt, kies Widgets en zoek Waterstand. Bij het plaatsen kies je per widget het meetpunt en, los van elkaar, hoeveel uur de grafiek terug (3 tot 24) en vooruit (6 tot 48) kijkt; houd de widget ingedrukt om dat later te wijzigen. De grafiek schuift elke 5 minuten mee. Tik op de widget om de app te openen."));
        if (MainActivity.WIDGETS) para(L.t("Een driehoekje en een gekleurd getal betekenen dat een grens van Rijkswaterstaat gehaald is."));
        section(L.t("Gegevens"));
        para(L.t("Alle gegevens komen rechtstreeks van Rijkswaterstaat (Waterwebservices), en voor België en Duitsland van de HIC, PEGELONLINE en het BSH. De wind komt van Open-Meteo. Metingen zijn voorlopig en kunnen later nog worden gecorrigeerd. Gebruik de app niet als enige bron voor de veiligheid op het water."));
        para(L.t("De app bewaart de laatste gegevens per meetpunt, zodat de grafiek meteen staat, ook zonder internet. Is de laatste meting ouder dan 25 minuten, dan staat bovenaan in geel van wanneer hij is en hoe oud."));
        section(L.t("Privacy"));
        para(L.t("Geen account, geen reclame en geen tracking. Je locatie blijft op je telefoon en dient alleen om het dichtstbijzijnde meetpunt te kiezen. De diensten waar de app gegevens ophaalt, krijgen alleen te zien welk meetpunt of gebied je bekijkt en, zoals bij elke verbinding, je IP-adres."));
        link(L.t("Privacyverklaring"), "https://doc-nl.github.io/waterstand/privacy.html" + (L.huidig.equals("en") ? "#en" : ""));
    }

    // ---- Over het getij ----------------------------------------------------------------

    private void getij() {
        section(L.t("Eb en vloed"));
        para(L.t("De maan trekt aan het water van de oceanen. Aan de kant van de aarde die naar de maan gekeerd is ontstaat zo een bult water, en aan de andere kant ook een. De aarde draait daar onderdoor, dus komen er per dag (24 uur en 50 minuten) twee hoogwaters en twee laagwaters langs."));
        para(L.t("Een getij duurt zo gemiddeld 12 uur en 25 minuten. Daardoor is het elke dag ongeveer 50 minuten later hoogwater dan de dag ervoor. Als het water stijgt heet dat vloed, als het zakt eb."));
        para(L.t("Het getij komt vanuit de Atlantische Oceaan als een golf de Noordzee in en draait daar tegen de klok in rond. Daarom is het in Vlissingen eerder hoogwater dan in Hoek van Holland, en daar weer eerder dan in Den Helder en Delfzijl. Het verschil tussen hoog en laag (het getijverschil) is bij Vlissingen bijna 4 meter, bij Den Helder ruim 1 meter."));
        section(L.t("Springtij en doodtij"));
        para(L.t("Ook de zon trekt aan het water, maar minder dan half zo sterk als de maan. Bij nieuwe en volle maan staan zon en maan op één lijn en versterken ze elkaar: springtij, met hogere hoogwaters en lagere laagwaters. Bij eerste en laatste kwartier werken ze elkaar tegen: doodtij, met een klein tijverschil."));
        para(L.t("Bij ons valt springtij zo'n twee à drie dagen na volle of nieuwe maan, omdat de getijgolf tijd nodig heeft om hier te komen. De app rekent het per meetpunt uit het astronomisch getij van Rijkswaterstaat: springtij is de dag met het grootste getijverschil (hoogwater min laagwater) vanaf nieuwe of volle maan en de vier dagen erna, doodtij de dag met het kleinste getijverschil vanaf eerste of laatste kwartier en de vier dagen erna. Een agger, een dubbel laagwater of een dubbele hoogwatertop telt daarbij één keer. Zo staan ze op het maanscherm, onder het maantje en in de getijkalender (S en D)."));
        section(L.t("Astronomisch, verwacht en gemeten"));
        legend(Theme.ASTRO, Theme.STIPPELS, L.t("Astronomisch getij"), L.t("jaren vooruit te berekenen uit de banen van maan en zon. Zo zou het water gaan zonder wind of luchtdruk en met een voor de periode normale afvoer van een rivier."));
        legend(Theme.FCST, Theme.DUN, L.t("Verwachting"), L.t("Rijkswaterstaat rekent met de weersverwachting en de afvoer van de rivieren uit wat het water echt gaat doen, ongeveer twee dagen vooruit."));
        legend(Theme.MEAS, Theme.VOL, L.t("Meting"), L.t("wat het water werkelijk deed, elke tien minuten gemeten."));
        section(L.t("Wind, luchtdruk en rivier"));
        para(L.t("Het verschil tussen meting en astronomisch heet opzet (of afzet als het water lager staat)."));
        bullet(L.t("Wind: een harde wind uit het noordwesten stuwt het Noordzeewater tegen de kust op. Bij storm kan het water meer dan 2 meter hoger komen dan het astronomisch getij. Oostenwind blaast het water juist weg: dan valt het laagwater extra laag."));
        bullet(L.t("Luchtdruk: bij lage luchtdruk staat het water hoger, ongeveer 1 cm per hectopascal."));
        bullet(L.t("Rivierafvoer: in de rivieren, zoals bij Dordrecht, komt er ook water van boven. Bij veel afvoer van Rijn en Maas staat het water hoger en is het getij kleiner; hoe verder landinwaarts, hoe meer de rivier het wint van het getij."));
        section(L.t("Wat is een agger?"));
        para(L.t("Een agger is een dubbel laagwater (of dubbel hoogwater): het water zakt, stijgt een klein beetje, en zakt daarna nog een keer. Er zijn dan twee laagwaters kort na elkaar, met een paar uur ertussen."));
        LayoutParams sp = new LayoutParams(-1, px(120));
        sp.setMargins(0, px(10), 0, 0);
        body.addView(new AggerSketch(getContext()), sp);
        TextView cap = text(12, Theme.DIM);
        cap.setText(L.t("blauw: met agger · gestippeld: gewoon getij"));
        cap.setGravity(Gravity.END);
        cap.setPadding(0, 0, 0, px(10));
        body.addView(cap, new LayoutParams(-1, -2));
        para(L.t("Het ontstaat doordat de getijgolf in de ondiepe Noordzee vervormt. Naast het gewone getij van twee keer per dag ontstaan dan kleinere getijden van vier en zes keer per dag. Waar die op een bepaalde manier samenvallen, krijgt de getijkromme een extra deuk rond laagwater."));
        para(L.t("De bekendste agger is die van Hoek van Holland. Ook in de Nieuwe Waterweg en de Oude Maas zie je hem nog, langs de kust van Holland in mindere mate. Rond Den Helder kan juist het hoogwater een dubbele top hebben."));
        para(L.t("Bij een agger toont de app bij LW het eerstvolgende laagwater, en zet het andere laagwater van die agger eronder: \"agger · 2e laagwater\" met tijd en stand, of \"1e laagwater was\" als het eerste al voorbij is."));
    }

    // ---- Bouwstenen ---------------------------------------------------------------------

    private TextView text(float sp, int color) {
        TextView t = new TextView(getContext());
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        t.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        return t;
    }

    private void section(String title) {
        TextView t = text(18, Theme.TEXT);
        t.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        t.setText(title);
        Theme.kop(t);
        t.setPadding(0, px(20), 0, px(4));
        body.addView(t, new LayoutParams(-1, -2));
    }

    private void para(String s) {
        TextView t = text(15, Theme.STN);
        t.setText(s);
        t.setPadding(0, px(4), 0, px(4));
        body.addView(t, new LayoutParams(-1, -2));
    }

    private void link(String s, final String url) {
        TextView t = text(15, Theme.MEAS);
        SpannableStringBuilder sb = new SpannableStringBuilder(s);
        sb.setSpan(new UnderlineSpan(), 0, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        t.setText(sb);
        t.setPadding(0, px(12), 0, px(12));
        t.setOnClickListener(new OnClickListener() {
            @Override
            public void onClick(View v) {
                try {
                    getContext().startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
                } catch (Exception ignored) {
                }
            }
        });
        body.addView(t, new LayoutParams(-1, -2));
    }

    private void bullet(String s) {
        TextView t = text(15, Theme.STN);
        SpannableStringBuilder sb = new SpannableStringBuilder();
        sb.append(Format.DOT + "  ");
        sb.setSpan(new ForegroundColorSpan(Theme.DIM), 0, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        sb.append(s);
        t.setText(sb);
        t.setPadding(0, px(3), 0, px(3));
        body.addView(t, new LayoutParams(-1, -2));
    }

    private void legend(int color, int lijn, String name, String s) {
        TextView t = text(15, Theme.STN);
        SpannableStringBuilder sb = new SpannableStringBuilder();
        sb.append(lijn == Theme.STIPPELS ? "┄ " : lijn == Theme.DUN ? "─ " : "━ ");
        sb.append(name);
        sb.setSpan(new ForegroundColorSpan(color), 0, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        sb.setSpan(new StyleSpan(Typeface.BOLD), 2, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        sb.append(": ").append(s);
        t.setText(sb);
        t.setPadding(0, px(3), 0, px(3));
        body.addView(t, new LayoutParams(-1, -2));
    }

    /** Schets van een getijkromme met een agger (blauw) tegenover een gewoon getij (gestippeld). */
    private static final class AggerSketch extends View {
        private final Paint plain = new Paint(Paint.ANTI_ALIAS_FLAG), real = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float dp;

        AggerSketch(Context c) {
            super(c);
            dp = c.getResources().getDisplayMetrics().density;
            plain.setStyle(Paint.Style.STROKE);
            plain.setStrokeWidth(1.5f * dp);
            plain.setColor(Theme.ASTRO);
            plain.setPathEffect(new DashPathEffect(new float[] {5 * dp, 4 * dp}, 0));
            real.setStyle(Paint.Style.STROKE);
            real.setStrokeWidth(2.5f * dp);
            real.setColor(Theme.MEAS);
            dot.setColor(Theme.TEXT);
            setContentDescription(L.t("Schets van een getijkromme met twee laagwaters kort na elkaar"));
        }

        /** Getij met een kwart- en zesdedaagse component, zoals bij Hoek van Holland (vorm, geen echte waarden). */
        private static double agger(double x) {
            double w = 2 * Math.PI * x;
            return Math.cos(w) + 0.35 * Math.cos(2 * w + 0.3) - 0.1 * Math.cos(3 * w);
        }

        private float y(double v) {
            return (float) (getHeight() * (0.5 - v * 0.32));
        }

        @Override
        protected void onDraw(Canvas c) {
            final int n = 200;
            final double span = 1.6;
            Path a = new Path(), b = new Path();
            float[] ys = new float[n + 1];
            for (int i = 0; i <= n; ++i) {
                double x = (double) i / n, t = x * span - 0.1;
                float px = (float) (x * getWidth());
                float py = y(Math.cos(2 * Math.PI * t));
                ys[i] = y(agger(t));
                if (i == 0) {
                    a.moveTo(px, py);
                    b.moveTo(px, ys[i]);
                } else {
                    a.lineTo(px, py);
                    b.lineTo(px, ys[i]);
                }
            }
            c.drawPath(a, plain);
            c.drawPath(b, real);
            for (int i = 1; i < n; ++i) {
                if (ys[i] > ys[i - 1] && ys[i] >= ys[i + 1]) c.drawCircle((float) i / n * getWidth(), ys[i], 4 * dp, dot);
            }
        }
    }
}
