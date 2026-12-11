/// Wijzigingen per versie, nieuwste eerst. Getoond via "Wat is er nieuw" in de instellingen.
enum Changelog {
    struct Version: Identifiable {
        let name: String
        let lines: [String]

        var id: String { name }
    }

    static let versions: [Version] = [
        Version(name: "2.4", lines: [
            "Getijkalender (kalenderknop onderaan, of via het maanscherm): kies een datum en zie per dag hoog- en laagwater met tijd en hoogte, het getijverschil, springtij (S) en doodtij (D), de maanfasen en zon en maan op en onder. Volgens het astronomisch getij van Rijkswaterstaat, nu tot en met eind 2027.",
            "Tik op een dag voor de dagkaart, en op Dag bekijken voor de getijlijn van die dag. Veeg over de kalender voor de vorige of volgende maand of dag.",
        ]),
        Version(name: "2.3", lines: [
            "Noordzee: 12 platforms en meetpalen op zee, zoals A12, F3, J6, K13a, K14, L9, Europlatform, Goeree lichteiland, Ameland Westgat, Hollandse Kust Noord en Zuid en Borssele Windpark Alpha. Op zee meet Rijkswaterstaat t.o.v. gemiddeld zeeniveau (cm MSL) in plaats van NAP; de meeste hebben ook astronomisch getij, een verwachting is er niet.",
            "De vaarplanner heet nu Stromingplanner (bootje onderaan). Het is nog een testfunctie: de uitkomst is een hulpmiddel, controleer altijd zelf.",
            "Ook nieuw: Epen Geul Cottessen (alleen meting, zet \"Meetpunten met alleen een meting\" aan), Brouwersdam Brouwershavense Gat 8, Sint Annaland haven en Kralendijk op Bonaire.",
            "Nieuwe informatiepagina (i-knop onderaan) met een korte handleiding en uitleg over het getij.",
            "Maanscherm: kruisje rechtsboven om te sluiten; het maantje heeft een rand en toont de naam van de fase, zodat ook nieuwe maan goed te zien is.",
            "Sneller: de grafiek komt de eerste keer in één verzoek bij Rijkswaterstaat binnen. De watertemperatuur komt van de minst diepe meting.",
        ]),
        Version(name: "2.2", lines: [
            "Belgische getijpunten (HIC, Waterbouwkundig Laboratorium): zet België aan bij Landen. 27 punten aan de kust en langs de Zeeschelde, Durme, Nete, Dijle en Zenne, met meting, verwachting en astronomisch getij, in cm TAW.",
            "Duitse Noordzeekust, Elbe, Weser en Ems: nu ook astronomisch getij en een verwachting van het BSH. Het getij begint vandaag om 9:00; van eerder levert het BSH het niet. Aan de Oostzee alleen de verwachting (daar is nauwelijks getij).",
            "Kaart: het gekozen meetpunt staat groen met een vinkje, zonder half vakje met \"Gek\" erin. Belgische punten zijn geel.",
            "Kaart: met het locatiepijltje rechtsonder ga je terug naar automatisch, het meetpunt het dichtst bij je.",
        ]),
        Version(name: "2.1", lines: [
            "Duitse meetpunten (PEGELONLINE van de Duitse waterwegbeheerder): zet Duitsland aan bij Landen in de instellingen. Bij ruim 40 punten aan Rijn, Elbe, Oder en Donau ook een verwachting; Duitse punten tonen de stand op de peilschaal (cm pegel) en hebben geen astronomisch getij.",
            "Per land een schakelaar: van een land dat uit staat worden geen meetpunten getoond en geen gegevens opgehaald.",
            "Meetpunt kiezen op de kaart: tik in de meetpuntenlijst rechtsboven op het kaartje. Tik op een speld en dan op Kies.",
        ]),
        Version(name: "2.0", lines: [
            "Knijp de grafiek helemaal uit tot 4 dagen: 48 uur terug tot 48 uur vooruit in één beeld.",
            "Uren terug en vooruit in de instellingen nu tot 48 (per uur tot 12, daarna 18, 24, 36 en 48).",
            "Schuif je de lijn naar de toekomst, dan staat \"Verwacht\" niet meer dubbel onder het grote getal.",
            "De grafiek springt niet meer op en neer bij het schuiven bij meetpunten zonder astronomisch getij, zoals Antwerpen.",
            "Onderaan de instellingen een uitgebreidere bronvermelding met een link naar de uitleg van Rijkswaterstaat over deze open data. In de vaarplanner zijn de bronnen (RWSOS en Open-Meteo) nu links.",
            "Bij rivierpunten loopt de verwachting van Rijkswaterstaat ongeveer 32 uur vooruit; het astronomisch getij altijd de volle 48 uur.",
        ]),
        Version(name: "1.9", lines: [
            "Widgets voor het beginscherm: klein met de waterstand, klein met een grafiekje, en breed met waterstand, grafiek en het volgende hoog- en laagwater.",
            "Per widget kies je het meetpunt (automatisch het dichtstbijzijnde, of vast) en hoe ver de grafiek terug en vooruit kijkt. Houd de widget ingedrukt en kies Wijzig widget.",
            "Voorbij een grens van Rijkswaterstaat kleurt het getal in de widget in de kleur van die grens. Tik op de widget om de app bij dat meetpunt te openen.",
        ]),
        Version(name: "1.8", lines: [
            "Schuif je de lijn terug naar een moment dat al gemeten is, dan staat daar de gemeten waterstand (blauw), niet meer wat er destijds verwacht werd. De verwachting alleen waar nog geen meting is.",
            "In het gemeten verleden laat de legenda geen \"Verwacht\" meer zien, wel astronomisch en de opzet.",
        ]),
        Version(name: "1.7", lines: [
            "Maanscherm (tik op de maan): burgerlijke en nautische schemering, van eerste licht tot donker.",
            "Nieuw op het maanscherm: het getijverschil bij jouw meetpunt, vandaag tegenover gemiddeld, met staafjes per dag voor de komende vier weken.",
            "Springtij en doodtij met datum, uit het astronomisch getij van Rijkswaterstaat voor dit meetpunt zelf (dat kan een paar dagen afwijken van de maanstand).",
        ]),
        Version(name: "1.6", lines: [
            "Voorbij een grens houden de lijnen hun eigen kleur (blauw = gemeten, oranje = verwachting). Het vlak tussen de lijn en de grens kleurt in de kleur van die grens.",
            "Verlaagde waterstand is nu paars, zodat hij niet meer lijkt op de blauwe meting.",
        ]),
        Version(name: "1.5", lines: [
            "Sneller: de drie reeksen (meting, verwachting, astronomisch) worden tegelijk opgehaald in plaats van na elkaar.",
            "Bij starten en bij vegen naar een ander meetpunt staat de grafiek meteen, uit de laatst opgehaalde gegevens; daarna wordt bijgewerkt.",
            "Verversen haalt alleen op wat nieuw is: ruim driekwart minder data per keer.",
        ]),
        Version(name: "1.4", lines: [
            "Nieuw: regel onder hoog- en laagwater met de watertemperatuur en de afvoer van Rijn (Lobith) en Maas (Megen). De pijl toont of de afvoer de komende 24 uur stijgt of daalt.",
            "De temperatuur komt van het dichtstbijzijnde meetpunt dat die meet (tot 40 km); bij Dordrecht is dat Kinderdijk. Tik op de regel voor tijd, afstand, verwachting en hoogste afvoer.",
            "Uit te zetten in de instellingen.",
        ]),
        Version(name: "1.3", lines: [
            "Nieuw: Vaarplanner (bootje onderaan). Beste vertrektijd van de Prins Clausbrug (Wantij) naar de Kilmonding bij Bruggehof en terug, of hoe laat je moet vertrekken om op tijd aan te komen.",
            "Rekent met de stroomverwachting van Rijkswaterstaat op de Merwede, de Oude Maas en de Kil, de windverwachting, het donker en de Prins Hendrikbrug (bedieningstijden en doorvaarthoogte bij de verwachte waterstand).",
        ]),
        Version(name: "1.2", lines: [
            "Grafiek: sleep met één vinger de lijn zelf naar een tijdstip, ook tot aan de randen; het grote getal loopt mee.",
            "Twee vingers: knijpen om te zoomen en samen opzij om te schuiven. Dubbeltik of \u{21BA} Nu brengt je terug.",
            "Geen vaste zoomstanden meer bij een tik. De grafiek start op 12 uur terug en 12 uur vooruit; links en rechts eronder staat hoe ver hij reikt (bijv. \u{2212}12 uur, +1,5 dag).",
            "Alarm: kies Uit, RWS of Eigen. Alle vijf de grenzen van Rijkswaterstaat (verlaagd, licht verhoogd, verhoogd, hoogwater, extreem) als lijn, zodra ze binnen de grafiek vallen. Onder de ondergrens: \"Verlaagde waterstand\".",
            "Bij een grens staat in de bovenste regel de tijd van de meting en de melding, zonder de waterstand (die staat al groot in beeld).",
            "Veeg over de naam of het getal voor het volgende of vorige meetpunt op afstand.",
            "Nachtmodus Uit, Aan of Auto: rood en gedimd; Auto volgt het donkere thema van je telefoon.",
        ]),
        Version(name: "1.0", lines: [
            "Eerste versie voor iPhone en iPad, met alles van de Android-app (versie 1.8).",
            "Waterstand van het dichtstbijzijnde meetpunt met meting, verwachting en astronomisch getij, hoog- en laagwater met agger, opzet, maan, zon en alarmgrenzen.",
            "Grafiek: knijp om te zoomen (1 tot 48 uur), sleep om terug of vooruit te kijken; het grote getal en de legenda volgen de cursor, in de kleur van de lijn (blauw gemeten, rood verwacht). Dubbeltik of \u{21BA} nu brengt je terug.",
            "Lange meetpuntnaam: tik erop en hij schuift een keer door. Lang drukken op de naam: meetpunt kiezen.",
            "Meetpuntenlijst op naam of afstand, met zoeken.",
        ]),
    ]
}
