package io.github.docnl.waterstand;

/** Wijzigingen per versie, nieuwste eerst. Getoond via "Wat is er nieuw" in de instellingen. */
final class Changelog {
    private Changelog() {
    }

    static final String[][] VERSIONS = {
        {"3.1", "Widgets: zet de waterstand op je beginscherm. Er zijn drie soorten: alleen het getal met hoog- en laagwater, een kleine grafiek en een brede grafiek. Elke widget krijgt een eigen meetpunt (of automatisch het dichtstbij) en voor de grafieken een eigen aantal uren. Tik op een widget om de app op dat meetpunt te openen.",
                "Stromingplanner (test): met het bootje bovenin reken je uit wanneer je het best tussen Dordrecht en de Kil vaart, met de stroming mee. Kies vertrekken of aankomen om, je vaarsnelheid (km/u of knopen) en de hoogte van je boot boven water (voor de brug). Nog een testfunctie."},
        {"3.0", "Zon en maan uitgebreid: burgerlijke en nautische schemering, en het getijverschil bij je meetpunt voor de komende vier weken als staafjes. Je ziet hoe groot het verschil tussen hoog- en laagwater vandaag is tegenover gemiddeld, en op welke dag het hier springtij en doodtij is (uit het astronomisch getij van Rijkswaterstaat).",
                "Informatie: met de i-knop onderaan (of vanuit de instellingen) een handleiding van de app en uitleg over het getij: eb en vloed, springtij en doodtij, opzet door wind, luchtdruk en rivier, en wat een agger is."},
        {"2.9", "Sneller: de grafiek staat bij het openen en bij vegen naar een ander meetpunt meteen klaar uit het geheugen. De eerste keer komen meting, verwachting en astronomisch getij in \u00e9\u00e9n verzoek; daarna haalt de app alleen het nieuwe stuk op (ruim driekwart minder gegevens).",
                "Watertemperatuur en afvoer: onder hoog- en laagwater de temperatuur van het dichtstbijzijnde meetpunt (de minst diepe opname) en de afvoer van de Rijn bij Lobith en de Maas bij Megen, met een pijl voor de verwachting. Tik erop voor details. Uit te zetten in de instellingen.",
                "Schuif je de lijn naar het verleden, dan zie je wat er gemeten is (niet wat er toen verwacht werd); \"Verwacht\" staat daar niet meer in de legenda.",
                "Voorbij een grens houden de lijnen hun eigen kleur (blauw gemeten, oranje verwacht); het vlak tussen lijn en grens krijgt de kleur van de grens. Verlaagde waterstand is nu paars, zodat hij niet op de blauwe meting lijkt."},
        {"2.8", "Kaart: met het locatiepijltje rechtsonder ga je terug naar automatisch, het meetpunt het dichtst bij je."},
        {"2.7", "Klaar voor Google Play: geschikt voor Android 16, en de terugknop sluit het zon-en-maanscherm ook met het nieuwe terug-gebaar."},
        {"2.6", "Epen Geul Cottessen (ruim 119 m boven NAP) toont nu zijn metingen, en de getallen links van de grafiek passen ook bij zulke hoge standen."},
        {"2.5", "Zon en maan: rechtsboven een kruisje om terug te gaan. Ergens tikken of de terugknop werkt ook nog.",
                "Het maantje naast het grote getal heeft een lichte rand, zodat je ook bij nieuwe maan ziet dat het de maan is. Eronder staat nu \"nieuwe maan\", \"volle maan\" of bijvoorbeeld \"wassend 34%\"."},
        {"2.4", "Noordzee: 12 platforms en meetpalen op zee, zoals A12, F3, J6, K13a, K14, L9, Europlatform, Goeree lichteiland, Ameland Westgat, Hollandse Kust Noord en Zuid en Borssele Windpark Alpha. Op zee meet Rijkswaterstaat t.o.v. gemiddeld zeeniveau (cm MSL) in plaats van NAP; de meeste hebben ook astronomisch getij, een verwachting is er niet.",
                "Ook nieuw: Epen Geul Cottessen (alleen meting, zet \"Meetpunten met alleen een meting\" aan), Brouwersdam Brouwershavense Gat 8, Sint Annaland haven en Kralendijk op Bonaire."},
        {"2.3", "Belgische getijpunten (HIC, Waterbouwkundig Laboratorium): zet Belgi\u00eb aan bij Landen in de instellingen. 27 punten aan de kust en langs de Zeeschelde, Durme, Nete, Dijle en Zenne, met meting, verwachting en astronomisch getij, in cm TAW.",
                "Duitse meetpunten (PEGELONLINE): zet Duitsland aan. Stand op de peilschaal (cm pegel), verwachting bij ruim 40 punten aan Rijn, Elbe, Oder en Donau. Aan de Noordzeekust en langs Elbe, Weser en Ems ook astronomisch getij en verwachting van het BSH (getij vanaf vandaag 9:00).",
                "Per land een schakelaar: van een land dat uit staat worden geen meetpunten getoond en geen gegevens opgehaald.",
                "Meetpunt kiezen op de kaart: tik in de meetpuntenlijst op Kaart, dan op een stip. Het gekozen meetpunt is groen."},
        {"2.2", "Knijp de grafiek helemaal uit tot 4 dagen: 48 uur terug tot 48 uur vooruit in \u00e9\u00e9n beeld.",
                "Uren terug en vooruit in de instellingen nu tot 48 (per uur tot 12, daarna 18, 24, 36 en 48).",
                "Schuif je de lijn naar de toekomst, dan staat \"Verwacht\" niet meer dubbel onder het grote getal.",
                "De grafiek springt niet meer op en neer als de tekst naast het grote getal langer wordt."},
        {"2.1", "Onderaan de instellingen een uitgebreidere bronvermelding: de gegevens zijn open data van Rijkswaterstaat. Tik erop voor de uitleg van Rijkswaterstaat over deze gegevens."},
        {"2.0", "Grafiek zoals op het grote ESP32-scherm en iOS: sleep met een vinger de cursorlijn (tot aan de randen), het grote getal loopt mee. Knijp of schuif met twee vingers. Dubbeltik of \u21BA Nu brengt je terug; een gewone tik doet niets meer.",
                "Start op 12 uur terug en 12 uur vooruit; links en rechts onder de grafiek staat hoe ver hij reikt (\"\u221212 uur\", \"+1,5 dag\").",
                "Alarm Uit / RWS / Eigen. Met RWS gelden alle vijf de grenzen van Rijkswaterstaat, ook verlaagde waterstand; een lijn verschijnt als die binnen de grafiek valt.",
                "Statusregel: tijd van de meting met de melding erachter, met dag (\"21:00 \u00b7 Verlaagde waterstand om zo 18:20\").",
                "Veeg over de naam of het getal voor het volgende of vorige meetpunt.",
                "Nachtmodus Uit / Aan / Auto: alles rood en gedimd; Auto volgt het donkere thema van je telefoon."},
        {"1.9", "Bij schuiven heeft het grote getal de kleur van de lijn: blauw voor gemeten, rood voor verwacht, grijs voor astro."},
        {"1.8", "Schuiven in de grafiek: de lijnen springen niet meer op en neer; de schaal loopt vloeiend mee.",
                "Verschuif je de grafiek, dan horen het grote getal en de legenda bij het tijdstip onder de cursorlijn (gemeten, anders verwacht), zoals op het grote ESP32-scherm."},
        {"1.7", "Lange meetpuntnaam: tik erop en hij schuift een keer door, zodat je de rest ziet.",
                "Meetpunt kiezen: lang drukken op de naam of tik op de regel eronder."},
        {"1.6", "Grafiek: knijp met twee vingers om traploos te zoomen (1 tot 48 uur), sleep met een vinger om terug of vooruit te kijken.",
                "Dubbeltik of de knop \u21BA nu brengt je terug naar nu.",
                "De app haalt nu 48 uur terug en vooruit op; middernacht staat als dag in de grafiek."},
        {"1.5", "Versie, maker en licentie onderaan de instellingen.",
                "Knop \"Wat is er nieuw\" met deze lijst.",
                "Verwacht en Astro in de legenda horen nu bij het tijdstip van de meting, net als de opzet."},
        {"1.4", "Meetpunten met alleen een meting (152 stuks op meren, kanalen en bij sluizen) staan achter een schakelaar in de instellingen, standaard uit."},
        {"1.3", "Meetpuntenlijst sorteren op naam of op afstand."},
        {"1.2", "307 meetpunten: alle plekken waar Rijkswaterstaat de waterhoogte t.o.v. NAP meet, ook op meren en kanalen.",
                "Plusteken bij een positieve waterstand."},
        {"1.1", "Geen astronomisch getij bij een meetpunt? Dan komt het van een meetpunt binnen 15 km, of de lijn blijft weg.",
                "De automatische keuze slaat meetpunten zonder actuele meting over."},
        {"1.0", "Eerste versie: waterstand van het dichtstbijzijnde meetpunt met meting, verwachting en astronomisch getij, hoog- en laagwater met agger, opzet, maan, zon en alarmgrenzen."},
    };

    static CharSequence text() {
        StringBuilder sb = new StringBuilder();
        for (String[] v : VERSIONS) {
            if (sb.length() > 0) sb.append("\n\n");
            sb.append("Versie ").append(v[0]);
            for (int i = 1; i < v.length; ++i) sb.append("\n").append(Format.DOT).append(" ").append(v[i]);
        }
        return sb;
    }
}
