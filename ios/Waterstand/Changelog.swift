/// Wijzigingen per versie, nieuwste eerst. Getoond via "Wat is er nieuw" in de instellingen.
enum Changelog {
    struct Version: Identifiable {
        let name: String
        let lines: [String]

        var id: String { name }
    }

    static let versions: [Version] = [
        Version(name: "1.0", lines: [
            "Eerste versie voor iPhone en iPad, met alles van de Android-app (versie 1.8).",
            "Waterstand van het dichtstbijzijnde meetpunt met meting, verwachting en astronomisch getij, hoog- en laagwater met agger, opzet, maan, zon en alarmgrenzen.",
            "Grafiek: knijp om te zoomen (1 tot 48 uur), sleep om terug of vooruit te kijken; het grote getal en de legenda volgen de cursor, in de kleur van de lijn (blauw gemeten, rood verwacht). Dubbeltik of \u{21BA} nu brengt je terug.",
            "Lange meetpuntnaam: tik erop en hij schuift een keer door. Lang drukken op de naam: meetpunt kiezen.",
            "Meetpuntenlijst op naam of afstand, met zoeken.",
        ]),
    ]
}
