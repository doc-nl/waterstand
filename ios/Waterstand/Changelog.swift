/// Wijzigingen per versie, nieuwste eerst. Getoond via "Wat is er nieuw" in de instellingen.
enum Changelog {
    struct Version: Identifiable {
        let name: String
        let lines: [String]

        var id: String { name }
    }

    static var versions: [Version] { [
        Version(name: "4.8", lines: [
            L("Getijkalender: dat het om het astronomisch getij gaat, zonder wind en afvoer, staat nu onderaan bij de hoogtemaat, in plaats van onder de naam van het meetpunt."),
        ]),
        Version(name: "4.7", lines: [
            L("Bij HW en LW op het hoofdscherm staat nu waar ze vandaan komen: verwacht, of astronomisch als er geen verwachting is."),
            L("Getijkalender: de naam van het meetpunt staat groot bovenaan, met eronder dat het om het astronomisch getij gaat, zonder wind en afvoer."),
        ]),
        Version(name: "4.6", lines: [
            L("Widgets met een grafiek: de keuze Standaard bij Uren terug en Uren vooruit is weg. Een nieuwe widget begint op 6 uur terug en 12 uur vooruit. Stond een widget nog op Standaard, kijk dan even of de uren kloppen."),
            L("De widgets volgen de taal van de app."),
            L("De app gebruikt nu overal dezelfde woorden, zoals locatie in plaats van plek."),
        ]),
        Version(name: "4.5", lines: [
            L("In de widgets staat cm NAP (of cm ALAT) nu onder HW en LW, omdat het voor alle hoogtes geldt. Het driehoekje bij een gehaalde grens staat voor het getal."),
        ]),
        Version(name: "4.4", lines: [
            L("Informatie (i-knop) aangevuld: wat de app doet als gegevens ouder worden, wat het driehoekje in de widget betekent, en een stukje over privacy met een link naar de privacyverklaring."),
        ]),
        Version(name: "4.3", lines: [
            L("Tik in de grafiek op een tijdstip en de lijn springt erheen. Slepen is niet meer nodig, maar kan nog steeds."),
            L("De lijnen in de grafiek en de widgets zijn nu ook zonder kleur uit elkaar te houden: gemeten is een dikke lijn, verwacht een dunne en astronomisch een gestreepte."),
            L("Grijze tekst en hulplijnen zijn lichter, zodat ze beter te lezen zijn. Een gekozen knop heeft ook een rand, en een widget toont een driehoekje als een grens gehaald is."),
            L("Staat Verminder beweging aan op je telefoon, dan schuift er niets meer: een lange naam staat op twee regels en de grafiek springt meteen naar de nieuwe schaal."),
            L("Stembediening en VoiceOver: elke knop is op naam te bedienen, ook ↺ Nu en de plus en min in de instellingen."),
            L("De getijkalender vermeldt overal of de hoogtes in cm NAP of cm ALAT zijn."),
        ]),
        Version(name: "4.2", lines: [
            L("Geeft Rijkswaterstaat (of een andere bron) even een leeg antwoord, dan blijven de grafiek en de meldingen die klaarstonden staan. Eerst werd alles dan gewist."),
            L("Hoog- en laagwater op het hoofdscherm lopen nu ook zonder internet door: is het voorbij, dan staat het volgende er. En een rimpeltje van een paar centimeter vlak na laagwater telt niet meer als het volgende laagwater (Botlek, Spijkenisse)."),
            L("Staat de hoogte t.o.v. ALAT aan, dan staat je eigen alarmgrens in de statusregel nu ook in cm ALAT."),
            L("Privacy: je laatst bekende locatie blijft op je telefoon en gaat niet meer mee in de reservekopie."),
        ]),
        Version(name: "4.1", lines: [
            L("Widgets met een grafiek: je kiest nu apart hoeveel uur de grafiek terugkijkt (3, 6, 12 of 24) en vooruitkijkt (6, 12, 24 of 48). Een nieuwe widget begint op 6 uur terug en 12 uur vooruit; widgets die er al staan houden hun bereik."),
        ]),
        Version(name: "4.0", lines: [
            L("Hoogte t.o.v. ALAT kan nu bij 77 meetpunten in plaats van 56. Nieuw zijn onder meer Breskens, Cadzand, Borssele, Holwerd, Termunterzijl en IJmuiden noordersluis west, en op de rivieren Dordrecht, Heinenoord, Krimpen aan de Lek, Krimpen aan den IJssel en Schoonhoven. Bij Spijkenisse is de waarde 1 cm bijgesteld."),
            L("Staat de hoogte t.o.v. ALAT aan, dan rekenen de getijkalender en de widgets nu ook in cm ALAT, bij meetpunten waar dat kan."),
        ]),
        Version(name: "3.9", lines: [
            L("Hoog- en laagwater staan er alleen nog bij meetpunten met getij. Bij een rivier zonder getij (zoals Venlo of Lobith) verschenen anders rimpels van een paar centimeter als hoog- en laagwater."),
            L("Getijkalender liggend: de maand staat links en de dagkaart rechts, zodat je ze tegelijk ziet."),
            L("Getijkalender: de uitleg van springtij en doodtij staat netjes onder elkaar en zegt nu \"meestal 1 tot 4 dagen\"; bij de dagkaart heet het gemiddelde nu maandgemiddelde."),
            L("Watertemperatuur en afvoer worden met VoiceOver nu in hele zinnen voorgelezen (\"neemt af\") in plaats van met pijltjes."),
        ]),
        Version(name: "3.8", lines: [
            L("Hoog- en laagwater: een lange, vlakke top (zoals bij Den Helder) telt nu als hoogwater, een agger alleen als de twee laagwaters binnen ongeveer 5 uur liggen, en staat er de dag bij als het hoog- of laagwater niet vandaag is (\"za 02:20\")."),
            L("Liggend met grotere tekst past alles beter: het grote getal wordt kleiner in plaats van afgekapt, de legenda gaat zo nodig over twee regels."),
            L("Zon en maan: springtij en doodtij bovenaan, en hoeveel dagen het nog duurt, komen nu uit het getij van je meetpunt, net als in de getijkalender. Onder het maantje op het hoofdscherm ook."),
            L("Springtij en doodtij volgen nu het getijverschil: springtij is de dag met het grootste verschil tussen hoog- en laagwater vanaf nieuwe of volle maan en de vier dagen erna, doodtij de dag met het kleinste verschil vanaf eerste of laatste kwartier. Een agger, dubbel laagwater of dubbele hoogwatertop (Den Helder) telt één keer. Getijkalender, maanscherm en hoofdscherm noemen dezelfde dag."),
        ]),
        Version(name: "3.7", lines: [
            L("Zie je bij het openen nog oude gegevens, dan staat er nu ook de datum bij, en hoe oud ze zijn in minuten, uren of dagen."),
            L("Getijkalender: LW, HW, tijden en hoogtes staan nu netjes onder elkaar, ook op een smaller scherm of met grotere tekst. Laagwater en hoogwater beginnen allebei bovenaan, zonder lege vakken ertussen. Past het niet naast elkaar, dan eerst zonder \"cm\" en anders onder elkaar op volgorde van tijd."),
        ]),
        Version(name: "3.6", lines: [
            L("Springtij en doodtij volgen nu het hoogwater: springtij is de dag met het hoogste hoogwater vanaf nieuwe of volle maan en de vier dagen erna, doodtij de dag met het laagste hoogwater vanaf eerste of laatste kwartier. Zo in de getijkalender en op het maanscherm."),
            L("Getijkalender: laagwater staat altijd links en hoogwater rechts, zodat ze niet meer van plek wisselen."),
            L("Getijkalender: valt springtij of doodtij op dezelfde dag als een maanfase, dan staan de S of D en het maantje er nu allebei."),
        ]),
        Version(name: "3.5", lines: [
            L("Melding bij grens: zet in de instellingen onder Alarm de melding aan en je krijgt een pushmelding zodra de meting of de verwachting voorbij een grens van Rijkswaterstaat of je eigen grens gaat, ook als de app dicht is. Kies zelf of hij op het moment zelf komt of tot 3 uur van tevoren."),
        ]),
        Version(name: "3.4", lines: [
            L("Wind bij het meetpunt: onder hoog- en laagwater de windrichting en windkracht in Beaufort, met een pijl waar de wind heen waait en de stoten als die flink harder zijn. Tik erop voor meer, met de wind voor de komende 12 uur. Werkt ook bij Belgische en Duitse meetpunten; uit te zetten in de instellingen (Wind). Weerdata door Open-Meteo.com."),
        ]),
        Version(name: "3.3", lines: [
            L("Getijkalender: tik op de naam van het meetpunt om meteen een ander meetpunt te kiezen, zonder eerst terug te gaan. De gekozen datum blijft staan."),
        ]),
        Version(name: "3.2", lines: [
            L("Siri: vraag \"Wat is de waterstand\", \"Wanneer is het hoogwater volgens Waterstand\" of \"Wanneer is het laagwater volgens Waterstand\" en Siri zegt het antwoord voor het dichtstbijzijnde meetpunt, zonder dat de app opengaat. De acties staan ook in de Opdrachten-app."),
        ]),
        Version(name: "3.1", lines: [
            L("VoiceOver leest de grafiek nu voor: de waterstand met trend, het volgende hoog- en laagwater, een gehaalde grens en welk stuk tijd je ziet. Veeg omhoog of omlaag om door de tijd te gaan; met de acties zoom en schuif je."),
            L("Audio Graphs: kies in de VoiceOver-rotor Grafiekdetails om de lijnen als toonhoogte te beluisteren."),
            L("Het grote getal wordt als één zin voorgelezen (\"Waterstand +85 cm NAP, stijgt 6 cm per uur\"), en hoog- en laagwater voluit. Volgend en vorig meetpunt zijn VoiceOver-acties op de naam en het getal."),
            L("De tekst volgt nu de Tekstgrootte van je telefoon (Instellingen > Toegankelijkheid > Weergave en tekstgrootte), op het hoofdscherm beperkt zodat alles blijft passen."),
        ]),
        Version(name: "3.0", lines: [
            L("Watertemperatuur en rivierafvoer hebben elk een eigen schakelaar in de instellingen."),
            L("Past de regel met temperatuur en afvoer niet op het scherm, dan gaat hij verder op een tweede regel in plaats van af te kappen."),
            L("Met de weergave Grotere tekst (Scherm en helderheid > Weergave) past het hoofdscherm nu ook: niets valt meer rechts van het scherm af."),
        ]),
        Version(name: "2.9", lines: [
            L("Informatie (i-knop) bijgewerkt met alles wat er de laatste tijd bij is gekomen: de getijkalender, het sluitkruisje, de getijklok op het maanscherm en meetpunten op zee (cm MSL)."),
        ]),
        Version(name: "2.8", lines: [
            L("Overal hetzelfde sluitkruisje rechtsboven om een scherm te sluiten, in plaats van knoppen als Klaar, Sluiten of Annuleren."),
            L("Getijkalender: tik op een dag in de datumkiezer en hij is meteen gekozen."),
        ]),
        Version(name: "2.7", lines: [
            L("Hoogte t.o.v. ALAT (zeekaart): zet dit aan in de instellingen en bij 56 getijmeetpunten aan zee, in de Wadden, Zeeland en de Nieuwe Waterweg staan het grote getal, de grafiek, hoog- en laagwater en de grenzen in cm boven ALAT, het vlak van de dieptes in de zeekaart. Op rivieren blijft het cm NAP."),
            L("Vul je de kaartdiepte van je locatie in, dan staat onder de grafiek de echte waterdiepte (of \"droog\"). NAP–ALAT komt van de Dienst der Hydrografie en is tot op ongeveer 30 cm nauwkeurig: houd altijd marge."),
        ]),
        Version(name: "2.6", lines: [
            L("Getijkalender (kalenderknop onderaan, of via het maanscherm): kies een datum en zie per dag hoog- en laagwater met tijd en hoogte, het getijverschil, springtij (S) en doodtij (D), de maanfasen en zon en maan op en onder. Volgens het astronomisch getij van Rijkswaterstaat, nu tot en met eind 2027."),
            L("Tik op een dag voor de dagkaart, en op Dag bekijken voor de getijlijn van die dag. Veeg over de kalender voor de vorige of volgende maand of dag."),
        ]),
        Version(name: "2.5", lines: [
            L("English: de hele app, de handleiding en de uitleg over het getij zijn nu ook in het Engels. Kies bij Taal in de instellingen Auto (volgt de taal van je telefoon), NL of EN."),
            L("Widgets volgen de taal van je telefoon."),
        ]),
        Version(name: "2.3", lines: [
            L("Noordzee: 12 platforms en meetpalen op zee, zoals A12, F3, J6, K13a, K14, L9, Europlatform, Goeree lichteiland, Ameland Westgat, Hollandse Kust Noord en Zuid en Borssele Windpark Alpha. Op zee meet Rijkswaterstaat t.o.v. gemiddeld zeeniveau (cm MSL) in plaats van NAP; de meeste hebben ook astronomisch getij, een verwachting is er niet."),
            L("Ook nieuw: Epen Geul Cottessen (alleen meting, zet \"Meetpunten met alleen een meting\" aan), Brouwersdam Brouwershavense Gat 8, Sint Annaland haven en Kralendijk op Bonaire."),
            L("Nieuwe informatiepagina (i-knop onderaan) met een korte handleiding en uitleg over het getij."),
            L("Maanscherm: kruisje rechtsboven om te sluiten; het maantje heeft een rand en toont de naam van de fase, zodat ook nieuwe maan goed te zien is."),
            L("Sneller: de grafiek komt de eerste keer in één verzoek bij Rijkswaterstaat binnen. De watertemperatuur komt van de minst diepe meting."),
        ]),
        Version(name: "2.2", lines: [
            L("Belgische getijpunten (HIC, Waterbouwkundig Laboratorium): zet België aan bij Landen. 27 punten aan de kust en langs de Zeeschelde, Durme, Nete, Dijle en Zenne, met meting, verwachting en astronomisch getij, in cm TAW."),
            L("Duitse Noordzeekust, Elbe, Weser en Ems: nu ook astronomisch getij en een verwachting van het BSH. Het getij begint vandaag om 9:00; van eerder levert het BSH het niet. Aan de Oostzee alleen de verwachting (daar is nauwelijks getij)."),
            L("Kaart: het gekozen meetpunt staat groen met een vinkje, zonder half vakje met \"Gek\" erin. Belgische punten zijn geel."),
            L("Kaart: met het locatiepijltje rechtsonder ga je terug naar automatisch, het meetpunt het dichtst bij je."),
        ]),
        Version(name: "2.1", lines: [
            L("Duitse meetpunten (PEGELONLINE van de Duitse waterwegbeheerder): zet Duitsland aan bij Landen in de instellingen. Bij ruim 40 punten aan Rijn, Elbe, Oder en Donau ook een verwachting; Duitse punten tonen de stand op de peilschaal (cm pegel) en hebben geen astronomisch getij."),
            L("Per land een schakelaar: van een land dat uit staat worden geen meetpunten getoond en geen gegevens opgehaald."),
            L("Meetpunt kiezen op de kaart: tik in de meetpuntenlijst rechtsboven op het kaartje. Tik op een speld en dan op Kies."),
        ]),
        Version(name: "2.0", lines: [
            L("Knijp de grafiek helemaal uit tot 4 dagen: 48 uur terug tot 48 uur vooruit in één beeld."),
            L("Uren terug en vooruit in de instellingen nu tot 48 (per uur tot 12, daarna 18, 24, 36 en 48)."),
            L("Schuif je de lijn naar de toekomst, dan staat \"Verwacht\" niet meer dubbel onder het grote getal."),
            L("De grafiek springt niet meer op en neer bij het schuiven bij meetpunten zonder astronomisch getij, zoals Antwerpen."),
            L("Onderaan de instellingen een uitgebreidere bronvermelding met een link naar de uitleg van Rijkswaterstaat over deze open data."),
            L("Bij rivierpunten loopt de verwachting van Rijkswaterstaat ongeveer 32 uur vooruit; het astronomisch getij altijd de volle 48 uur."),
        ]),
        Version(name: "1.9", lines: [
            L("Widgets voor het beginscherm: klein met de waterstand, klein met een grafiekje, en breed met waterstand, grafiek en het volgende hoog- en laagwater."),
            L("Per widget kies je het meetpunt (automatisch het dichtstbijzijnde, of vast) en hoe ver de grafiek terug en vooruit kijkt. Houd de widget ingedrukt en kies Wijzig widget."),
            L("Voorbij een grens van Rijkswaterstaat kleurt het getal in de widget in de kleur van die grens. Tik op de widget om de app bij dat meetpunt te openen."),
        ]),
        Version(name: "1.8", lines: [
            L("Schuif je de lijn terug naar een moment dat al gemeten is, dan staat daar de gemeten waterstand (blauw), niet meer wat er destijds verwacht werd. De verwachting alleen waar nog geen meting is."),
            L("In het gemeten verleden laat de legenda geen \"Verwacht\" meer zien, wel astronomisch en de opzet."),
        ]),
        Version(name: "1.7", lines: [
            L("Maanscherm (tik op de maan): burgerlijke en nautische schemering, van eerste licht tot donker."),
            L("Nieuw op het maanscherm: het getijverschil bij jouw meetpunt, vandaag tegenover gemiddeld, met staafjes per dag voor de komende vier weken."),
            L("Springtij en doodtij met datum, uit het astronomisch getij van Rijkswaterstaat voor dit meetpunt zelf (dat kan een paar dagen afwijken van de maanstand)."),
        ]),
        Version(name: "1.6", lines: [
            L("Voorbij een grens houden de lijnen hun eigen kleur (blauw = gemeten, oranje = verwachting). Het vlak tussen de lijn en de grens kleurt in de kleur van die grens."),
            L("Verlaagde waterstand is nu paars, zodat hij niet meer lijkt op de blauwe meting."),
        ]),
        Version(name: "1.5", lines: [
            L("Sneller: de drie reeksen (meting, verwachting, astronomisch) worden tegelijk opgehaald in plaats van na elkaar."),
            L("Bij starten en bij vegen naar een ander meetpunt staat de grafiek meteen, uit de laatst opgehaalde gegevens; daarna wordt bijgewerkt."),
            L("Verversen haalt alleen op wat nieuw is: ruim driekwart minder data per keer."),
        ]),
        Version(name: "1.4", lines: [
            L("Nieuw: regel onder hoog- en laagwater met de watertemperatuur en de afvoer van Rijn (Lobith) en Maas (Megen). De pijl toont of de afvoer de komende 24 uur stijgt of daalt."),
            L("De temperatuur komt van het dichtstbijzijnde meetpunt dat die meet (tot 40 km); bij Dordrecht is dat Kinderdijk. Tik op de regel voor tijd, afstand, verwachting en hoogste afvoer."),
            L("Uit te zetten in de instellingen."),
        ]),
        Version(name: "1.2", lines: [
            L("Grafiek: sleep met één vinger de lijn zelf naar een tijdstip, ook tot aan de randen; het grote getal loopt mee."),
            L("Twee vingers: knijpen om te zoomen en samen opzij om te schuiven. Dubbeltik of \u{21BA} Nu brengt je terug."),
            L("Geen vaste zoomstanden meer bij een tik. De grafiek start op 12 uur terug en 12 uur vooruit; links en rechts eronder staat hoe ver hij reikt (bijv. \u{2212}12 uur, +1,5 dag)."),
            L("Alarm: kies Uit, RWS of Eigen. Alle vijf de grenzen van Rijkswaterstaat (verlaagd, licht verhoogd, verhoogd, hoogwater, extreem) als lijn, zodra ze binnen de grafiek vallen. Onder de ondergrens: \"Verlaagde waterstand\"."),
            L("Bij een grens staat in de bovenste regel de tijd van de meting en de melding, zonder de waterstand (die staat al groot in beeld)."),
            L("Veeg over de naam of het getal voor het volgende of vorige meetpunt op afstand."),
            L("Nachtmodus Uit, Aan of Auto: rood en gedimd; Auto volgt het donkere thema van je telefoon."),
        ]),
        Version(name: "1.0", lines: [
            L("Eerste versie voor iPhone en iPad."),
            L("Waterstand van het dichtstbijzijnde meetpunt met meting, verwachting en astronomisch getij, hoog- en laagwater met agger, opzet, maan, zon en alarmgrenzen."),
            L("Grafiek: knijp om te zoomen (1 tot 48 uur), sleep om terug of vooruit te kijken; het grote getal en de legenda volgen de cursor, in de kleur van de lijn (blauw gemeten, rood verwacht). Dubbeltik of \u{21BA} nu brengt je terug."),
            L("Lange meetpuntnaam: tik erop en hij schuift een keer door. Lang drukken op de naam: meetpunt kiezen."),
            L("Meetpuntenlijst op naam of afstand, met zoeken."),
        ]),
    ] }
}
