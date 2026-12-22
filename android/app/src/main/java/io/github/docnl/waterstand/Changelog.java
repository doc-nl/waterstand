package io.github.docnl.waterstand;

/** Wijzigingen per versie, nieuwste eerst. Getoond via "Wat is er nieuw" in de instellingen. */
final class Changelog {
    private Changelog() {
    }

    /** In de taal van de app (daarom een methode en geen vaste tabel). */
    static String[][] versions() {
        return new String[][] {
        {"5.4", L.t("Bij HW en LW op het hoofdscherm staat nu waar ze vandaan komen: verwacht, of astronomisch als er geen verwachting is."),
                L.t("Getijkalender: de naam van het meetpunt staat groot bovenaan, met eronder dat het om het astronomisch getij gaat, zonder wind en afvoer."),
                L.t("De app gebruikt nu overal dezelfde woorden, zoals locatie in plaats van plek.")},
        {"5.3", L.t("Op smalle telefoons valt de tekst onder het maantje niet meer weg als het grote getal breed is, zoals +129 met \"verwacht\" ernaast. Het getal wordt dan iets kleiner.")},
        {"5.2", L.t("In de widgets staat cm NAP (of cm ALAT) nu onder HW en LW, omdat het voor alle hoogtes geldt. Het driehoekje bij een gehaalde grens staat voor het getal.")},
        {"5.1", L.t("Informatie (i-knop) aangevuld: wat de app doet als gegevens ouder worden, wat het driehoekje in de widget betekent, en een stukje over privacy met een link naar de privacyverklaring.")},
        {"5.0", L.t("Tik in de grafiek op een tijdstip en de lijn springt erheen. Slepen is niet meer nodig, maar kan nog steeds."),
                L.t("De lijnen in de grafiek en de widgets zijn nu ook zonder kleur uit elkaar te houden: gemeten is een dikke lijn, verwacht een dunne en astronomisch een gestreepte."),
                L.t("Grijze tekst en hulplijnen zijn lichter, zodat ze beter te lezen zijn. Een gekozen knop heeft ook een rand, en een widget toont een driehoekje als een grens gehaald is."),
                L.t("Staan animaties in Android uit, dan schuift er niets meer: een lange naam staat op twee regels en de grafiek springt meteen naar de nieuwe schaal."),
                L.t("TalkBack: de dagen van de getijkalender zijn nu voor te lezen en te kiezen, en de plus en min in de instellingen zeggen waar ze bij horen."),
                L.t("De getijkalender vermeldt overal of de hoogtes in cm NAP of cm ALAT zijn.")},
        {"4.9", L.t("Geeft Rijkswaterstaat (of een andere bron) even een leeg antwoord, dan blijven de grafiek en de meldingen die klaarstonden staan. Eerst werd alles dan gewist."),
                L.t("Hoog- en laagwater op het hoofdscherm lopen nu ook zonder internet door: is het voorbij, dan staat het volgende er. En een rimpeltje van een paar centimeter vlak na laagwater telt niet meer als het volgende laagwater (Botlek, Spijkenisse)."),
                L.t("Privacy: de app vraagt alleen nog je globale locatie, en je laatst bekende locatie gaat niet meer mee in de reservekopie. De afstand tot het meetpunt kan daardoor een paar kilometer afwijken.")},
        {"4.8", L.t("Widgets met een grafiek: je kiest nu apart hoeveel uur de grafiek terugkijkt (3, 6, 12 of 24) en vooruitkijkt (6, 12, 24 of 48). Een nieuwe widget begint op 6 uur terug en 12 uur vooruit; widgets die er al staan houden hun bereik.")},
        {"4.7", L.t("Hoogte t.o.v. ALAT kan nu bij 77 meetpunten in plaats van 56. Nieuw zijn onder meer Breskens, Cadzand, Borssele, Holwerd, Termunterzijl en IJmuiden noordersluis west, en op de rivieren Dordrecht, Heinenoord, Krimpen aan de Lek, Krimpen aan den IJssel en Schoonhoven. Bij Spijkenisse is de waarde 1 cm bijgesteld."),
                L.t("Staat de hoogte t.o.v. ALAT aan, dan rekenen de getijkalender en de widgets nu ook in cm ALAT, bij meetpunten waar dat kan.")},
        {"4.6", L.t("Hoog- en laagwater staan er alleen nog bij meetpunten met getij. Bij een rivier zonder getij (zoals Venlo of Lobith) verschenen anders rimpels van een paar centimeter als hoog- en laagwater."),
                L.t("Getijkalender: de uitleg van springtij en doodtij staat netjes onder elkaar en zegt nu \"meestal 1 tot 4 dagen\"; bij de dagkaart heet het gemiddelde nu maandgemiddelde."),
                L.t("Watertemperatuur en afvoer worden met TalkBack nu in hele zinnen voorgelezen (\"neemt af\") in plaats van met pijltjes.")},
        {"4.5", L.t("Hoog- en laagwater: een lange, vlakke top (zoals bij Den Helder) telt nu als hoogwater, een agger alleen als de twee laagwaters binnen ongeveer 5 uur liggen, en staat er de dag bij als het hoog- of laagwater niet vandaag is (\"za 02:20\")."),
                L.t("Liggend met grote letters past alles beter: de linkerkolom kan scrollen zodat de knoppen bereikbaar blijven, en opzet staat zo nodig op een tweede regel."),
                L.t("Zon en maan: springtij en doodtij bovenaan, en hoeveel dagen het nog duurt, komen nu uit het getij van je meetpunt, net als in de getijkalender. Onder het maantje op het hoofdscherm ook."),
                L.t("Meetpunt kiezen: in de lijst staat nu een zoekveld."),
                L.t("In het Engels staan Rijn en Maas op het hoofdscherm nu als Rhine en Meuse."),
                L.t("Springtij en doodtij volgen nu het getijverschil: springtij is de dag met het grootste verschil tussen hoog- en laagwater vanaf nieuwe of volle maan en de vier dagen erna, doodtij de dag met het kleinste verschil vanaf eerste of laatste kwartier. Een agger, dubbel laagwater of dubbele hoogwatertop (Den Helder) telt één keer. Getijkalender, maanscherm en hoofdscherm noemen dezelfde dag.")},
        {"4.4", L.t("Zie je bij het openen nog oude gegevens, dan staat er nu ook de datum bij, en hoe oud ze zijn in minuten, uren of dagen."),
                L.t("Getijkalender: LW, HW, tijden en hoogtes staan nu netjes onder elkaar, ook op een smaller scherm of met grotere tekst. Laagwater en hoogwater beginnen allebei bovenaan, zonder lege vakken ertussen. Past het niet naast elkaar, dan eerst zonder \"cm\" en anders onder elkaar op volgorde van tijd.")},
        {"4.3", L.t("Meetpunt kiezen onthoudt of je de lijst of de kaart gebruikte, zoals op de iPhone. Op de kaart staat linksboven een knop terug naar de lijst.")},
        {"4.2", L.t("Springtij en doodtij volgen nu het hoogwater: springtij is de dag met het hoogste hoogwater vanaf nieuwe of volle maan en de vier dagen erna, doodtij de dag met het laagste hoogwater vanaf eerste of laatste kwartier. Zo in de getijkalender en op het maanscherm."),
                L.t("Getijkalender: laagwater staat altijd links en hoogwater rechts, zodat ze niet meer van plek wisselen.")},
        {"4.1", L.t("Getijkalender: valt springtij of doodtij op dezelfde dag als een maanfase, dan staan de S of D en het maantje er nu allebei.")},
        {"4.0", L.t("Melding bij grens: zet in de instellingen onder Alarm de melding aan en je krijgt een pushmelding zodra de meting of de verwachting voorbij een grens van Rijkswaterstaat of je eigen grens gaat, ook als de app dicht is. Kies zelf of hij op het moment zelf komt of tot 3 uur van tevoren.")},
        {"3.9", L.t("Wind bij het meetpunt: onder hoog- en laagwater de windrichting en windkracht in Beaufort, met een pijl waar de wind heen waait en de stoten als die flink harder zijn. Tik erop voor meer, met de wind voor de komende 12 uur. Werkt ook bij Belgische en Duitse meetpunten; uit te zetten in de instellingen (Wind). Weerdata door Open-Meteo.com.")},
        {"3.8", L.t("Getijkalender: tik op de naam van het meetpunt om meteen een ander meetpunt te kiezen, zonder eerst terug te gaan. De gekozen datum blijft staan.")},
        {"3.7", L.t("Widgets: de grafiek schuift nu elke 5 minuten mee en na 15 minuten komen er nieuwe gegevens, zoals op de iPhone. Staat het scherm uit, dan gebeurt dat pas als je het weer aanzet, dus het kost geen extra batterij."),
                L.t("In de widgetkiezer zie je nu een voorbeeld van elke widget, en TalkBack leest bij een widget het meetpunt, de waterstand en het volgende hoog- en laagwater voor.")},
        {"3.6", L.t("TalkBack leest de grafiek nu voor: de waterstand met trend, het volgende hoog- en laagwater, een gehaalde grens en welk stuk tijd je ziet. Veeg omhoog of omlaag om door de tijd te gaan; in het menu Acties zoom en schuif je."),
                L.t("Het grote getal wordt als één zin voorgelezen (\"Waterstand +85 cm NAP, stijgt 6 cm per uur\"), en hoog- en laagwater voluit. Volgend en vorig meetpunt staan in het menu Acties op de naam en het getal.")},
        {"3.5", L.t("Watertemperatuur en rivierafvoer hebben elk een eigen schakelaar in de instellingen."),
                L.t("Past de regel met temperatuur en afvoer niet op het scherm, dan gaat hij verder op een tweede regel in plaats van af te kappen.")},
        {"3.4", L.t("Getijkalender (kalenderknop onderaan, of via het maanscherm): kies een datum en zie per dag hoog- en laagwater met tijd en hoogte, het getijverschil, springtij (S) en doodtij (D), de maanfasen en zon en maan op en onder. Volgens het astronomisch getij van Rijkswaterstaat, nu tot en met eind 2027."),
                L.t("Tik op een dag voor de dagkaart, en op Dag bekijken voor de getijlijn van die dag. Veeg over de kalender voor de vorige of volgende maand of dag."),
                L.t("Hoogte t.o.v. ALAT (zeekaart): zet dit aan in de instellingen en bij 56 getijmeetpunten aan zee, in de Wadden, Zeeland en de Nieuwe Waterweg staan het grote getal, de grafiek, hoog- en laagwater en de grenzen in cm boven ALAT, het vlak van de dieptes in de zeekaart. Op rivieren blijft het cm NAP."),
                L.t("Vul je de kaartdiepte van je locatie in, dan staat onder de grafiek de echte waterdiepte (of \"droog\"). NAP\u2013ALAT komt van de Dienst der Hydrografie en is tot op ongeveer 30 cm nauwkeurig: houd altijd marge.")},
        {"3.3", L.t("Overal hetzelfde sluitkruisje rechtsboven om een scherm te sluiten, in plaats van knoppen als Klaar, Sluiten of Annuleren.")},
        {"3.2", L.t("English: de hele app, de handleiding en de uitleg over het getij zijn nu ook in het Engels. Kies bij Taal in de instellingen Auto (volgt de taal van je telefoon), NL of EN."),
                L.t("De widgets volgen de taal van de app.")},
        {"3.1", L.t("Widgets: zet de waterstand op je beginscherm. Er zijn drie soorten: alleen het getal met hoog- en laagwater, een kleine grafiek en een brede grafiek. Elke widget krijgt een eigen meetpunt (of automatisch het dichtstbij) en voor de grafieken een eigen aantal uren. Tik op een widget om de app op dat meetpunt te openen.")},
        {"3.0", L.t("Zon en maan uitgebreid: burgerlijke en nautische schemering, en het getijverschil bij je meetpunt voor de komende vier weken als staafjes. Je ziet hoe groot het verschil tussen hoog- en laagwater vandaag is tegenover gemiddeld, en op welke dag het hier springtij en doodtij is (uit het astronomisch getij van Rijkswaterstaat)."),
                L.t("Informatie: met de i-knop onderaan (of vanuit de instellingen) een handleiding van de app en uitleg over het getij: eb en vloed, springtij en doodtij, opzet door wind, luchtdruk en rivier, en wat een agger is.")},
        {"2.9", L.t("Sneller: de grafiek staat bij het openen en bij vegen naar een ander meetpunt meteen klaar uit het geheugen. De eerste keer komen meting, verwachting en astronomisch getij in \u00e9\u00e9n verzoek; daarna haalt de app alleen het nieuwe stuk op (ruim driekwart minder gegevens)."),
                L.t("Watertemperatuur en afvoer: onder hoog- en laagwater de temperatuur van het dichtstbijzijnde meetpunt (de minst diepe opname) en de afvoer van de Rijn bij Lobith en de Maas bij Megen, met een pijl voor de verwachting. Tik erop voor details. Uit te zetten in de instellingen."),
                L.t("Schuif je de lijn naar het verleden, dan zie je wat er gemeten is (niet wat er toen verwacht werd); \"Verwacht\" staat daar niet meer in de legenda."),
                L.t("Voorbij een grens houden de lijnen hun eigen kleur (blauw gemeten, oranje verwacht); het vlak tussen lijn en grens krijgt de kleur van de grens. Verlaagde waterstand is nu paars, zodat hij niet op de blauwe meting lijkt.")},
        {"2.8", L.t("Kaart: met het locatiepijltje rechtsonder ga je terug naar automatisch, het meetpunt het dichtst bij je.")},
        {"2.7", L.t("Klaar voor Google Play: geschikt voor Android 16, en de terugknop sluit het zon-en-maanscherm ook met het nieuwe terug-gebaar.")},
        {"2.6", L.t("Epen Geul Cottessen (ruim 119 m boven NAP) toont nu zijn metingen, en de getallen links van de grafiek passen ook bij zulke hoge standen.")},
        {"2.5", L.t("Zon en maan: rechtsboven een kruisje om terug te gaan. Ergens tikken of de terugknop werkt ook nog."),
                L.t("Het maantje naast het grote getal heeft een lichte rand, zodat je ook bij nieuwe maan ziet dat het de maan is. Eronder staat nu \"nieuwe maan\", \"volle maan\" of bijvoorbeeld \"wassend 34%\".")},
        {"2.4", L.t("Noordzee: 12 platforms en meetpalen op zee, zoals A12, F3, J6, K13a, K14, L9, Europlatform, Goeree lichteiland, Ameland Westgat, Hollandse Kust Noord en Zuid en Borssele Windpark Alpha. Op zee meet Rijkswaterstaat t.o.v. gemiddeld zeeniveau (cm MSL) in plaats van NAP; de meeste hebben ook astronomisch getij, een verwachting is er niet."),
                L.t("Ook nieuw: Epen Geul Cottessen (alleen meting, zet \"Meetpunten met alleen een meting\" aan), Brouwersdam Brouwershavense Gat 8, Sint Annaland haven en Kralendijk op Bonaire.")},
        {"2.3", L.t("Belgische getijpunten (HIC, Waterbouwkundig Laboratorium): zet Belgi\u00eb aan bij Landen in de instellingen. 27 punten aan de kust en langs de Zeeschelde, Durme, Nete, Dijle en Zenne, met meting, verwachting en astronomisch getij, in cm TAW."),
                L.t("Duitse meetpunten (PEGELONLINE): zet Duitsland aan. Stand op de peilschaal (cm pegel), verwachting bij ruim 40 punten aan Rijn, Elbe, Oder en Donau. Aan de Noordzeekust en langs Elbe, Weser en Ems ook astronomisch getij en verwachting van het BSH (getij vanaf vandaag 9:00)."),
                L.t("Per land een schakelaar: van een land dat uit staat worden geen meetpunten getoond en geen gegevens opgehaald."),
                L.t("Meetpunt kiezen op de kaart: tik in de meetpuntenlijst op Kaart, dan op een stip. Het gekozen meetpunt is groen.")},
        {"2.2", L.t("Knijp de grafiek helemaal uit tot 4 dagen: 48 uur terug tot 48 uur vooruit in \u00e9\u00e9n beeld."),
                L.t("Uren terug en vooruit in de instellingen nu tot 48 (per uur tot 12, daarna 18, 24, 36 en 48)."),
                L.t("Schuif je de lijn naar de toekomst, dan staat \"Verwacht\" niet meer dubbel onder het grote getal."),
                L.t("De grafiek springt niet meer op en neer als de tekst naast het grote getal langer wordt.")},
        {"2.1", L.t("Onderaan de instellingen een uitgebreidere bronvermelding: de gegevens zijn open data van Rijkswaterstaat. Tik erop voor de uitleg van Rijkswaterstaat over deze gegevens.")},
        {"2.0", L.t("Grafiek zoals op het grote ESP32-scherm en iOS: sleep met een vinger de cursorlijn (tot aan de randen), het grote getal loopt mee. Knijp of schuif met twee vingers. Dubbeltik of \u21BA Nu brengt je terug; een gewone tik doet niets meer."),
                L.t("Start op 12 uur terug en 12 uur vooruit; links en rechts onder de grafiek staat hoe ver hij reikt (\"\u221212 uur\", \"+1,5 dag\")."),
                L.t("Alarm Uit / RWS / Eigen. Met RWS gelden alle vijf de grenzen van Rijkswaterstaat, ook verlaagde waterstand; een lijn verschijnt als die binnen de grafiek valt."),
                L.t("Statusregel: tijd van de meting met de melding erachter, met dag (\"21:00 \u00b7 Verlaagde waterstand om zo 18:20\")."),
                L.t("Veeg over de naam of het getal voor het volgende of vorige meetpunt."),
                L.t("Nachtmodus Uit / Aan / Auto: alles rood en gedimd; Auto volgt het donkere thema van je telefoon.")},
        {"1.9", L.t("Bij schuiven heeft het grote getal de kleur van de lijn: blauw voor gemeten, rood voor verwacht, grijs voor astro.")},
        {"1.8", L.t("Schuiven in de grafiek: de lijnen springen niet meer op en neer; de schaal loopt vloeiend mee."),
                L.t("Verschuif je de grafiek, dan horen het grote getal en de legenda bij het tijdstip onder de cursorlijn (gemeten, anders verwacht), zoals op het grote ESP32-scherm.")},
        {"1.7", L.t("Lange meetpuntnaam: tik erop en hij schuift een keer door, zodat je de rest ziet."),
                L.t("Meetpunt kiezen: lang drukken op de naam of tik op de regel eronder.")},
        {"1.6", L.t("Grafiek: knijp met twee vingers om traploos te zoomen (1 tot 48 uur), sleep met een vinger om terug of vooruit te kijken."),
                L.t("Dubbeltik of de knop \u21BA nu brengt je terug naar nu."),
                L.t("De app haalt nu 48 uur terug en vooruit op; middernacht staat als dag in de grafiek.")},
        {"1.5", L.t("Versie, maker en licentie onderaan de instellingen."),
                L.t("Knop \"Wat is er nieuw\" met deze lijst."),
                L.t("Verwacht en Astro in de legenda horen nu bij het tijdstip van de meting, net als de opzet.")},
        {"1.4", L.t("Meetpunten met alleen een meting (152 stuks op meren, kanalen en bij sluizen) staan achter een schakelaar in de instellingen, standaard uit.")},
        {"1.3", L.t("Meetpuntenlijst sorteren op naam of op afstand.")},
        {"1.2", L.t("307 meetpunten: alle plekken waar Rijkswaterstaat de waterstand t.o.v. NAP meet, ook op meren en kanalen."),
                L.t("Plusteken bij een positieve waterstand.")},
        {"1.1", L.t("Geen astronomisch getij bij een meetpunt? Dan komt het van een meetpunt binnen 15 km, of de lijn blijft weg."),
                L.t("De automatische keuze slaat meetpunten zonder actuele meting over.")},
        {"1.0", L.t("Eerste versie: waterstand van het dichtstbijzijnde meetpunt met meting, verwachting en astronomisch getij, hoog- en laagwater met agger, opzet, maan, zon en alarmgrenzen.")},
        };
    }

    static CharSequence text() {
        StringBuilder sb = new StringBuilder();
        for (String[] v : versions()) {
            if (sb.length() > 0) sb.append("\n\n");
            sb.append(L.t("Versie {0}", v[0]));
            for (int i = 1; i < v.length; ++i) sb.append("\n").append(Format.DOT).append(" ").append(v[i]);
        }
        return sb;
    }
}
