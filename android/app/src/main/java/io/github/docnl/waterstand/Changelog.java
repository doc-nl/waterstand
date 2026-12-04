package io.github.docnl.waterstand;

/** Wijzigingen per versie, nieuwste eerst. Getoond via "Wat is er nieuw" in de instellingen. */
final class Changelog {
    private Changelog() {
    }

    static final String[][] VERSIONS = {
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
