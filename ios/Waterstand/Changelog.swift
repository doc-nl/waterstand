/// Wat de app kan en, vanaf de volgende versie, de wijzigingen per versie (nieuwste eerst).
/// Getoond via "Over deze versie" in de instellingen. De eerste versie beschrijft alle functies.
enum Changelog {
    struct Version: Identifiable {
        let name: String
        var intro: String? = nil
        let lines: [String]

        var id: String { name }
    }

    static var versions: [Version] { [
        Version(name: "2026.12.1", intro: L("De eerste versie. Dit kan de app:"), lines: [
            L("Waterstand van het dichtstbijzijnde meetpunt, met de trend in cm per uur, de opzet en het volgende hoog- en laagwater, ook bij een agger (dubbel laagwater)."),
            L("Grafiek met de meting, de verwachting en het astronomisch getij, tot 48 uur terug en 48 uur vooruit. Tik op een tijdstip of sleep de lijn, en knijp met twee vingers om te zoomen."),
            L("Ruim 300 meetpunten van Rijkswaterstaat, langs de kust, de rivieren en de meren en op de Noordzee. Kies er een uit de lijst of op de kaart, of veeg over de naam naar het volgende meetpunt. Meetpunten met alleen een meting, en die in België en Duitsland, zet je aan in de instellingen."),
            L("Getijkalender: hoog- en laagwater, getijverschil, maanfasen, springtij en doodtij voor elke dag die je kiest, nu tot en met eind 2027."),
            L("Zon en maan: op- en ondergang, schemering, maanfase, getijklok en het getijverschil voor de komende vier weken."),
            L("Alarm: de grenzen van Rijkswaterstaat of een eigen grens, als lijn in de grafiek. Als je wilt met een pushmelding als het water een grens passeert, tot 3 uur van tevoren."),
            L("Wind bij het meetpunt, watertemperatuur in de buurt en de afvoer van Rijn en Maas, elk apart aan of uit te zetten."),
            L("Hoogte t.o.v. ALAT, het vlak van de zeekaart, bij 77 meetpunten. Vul de kaartdiepte van je locatie in en je ziet de echte waterdiepte."),
            L("Drie widgets voor je beginscherm, elk met een eigen meetpunt. Bij een widget met grafiek kies je ook hoeveel uur hij terug en vooruit kijkt."),
            L("Siri: vraag naar de waterstand of het volgende hoog- of laagwater, zonder de app te openen."),
            L("Nachtmodus: rood en gedimd. Het scherm kan aan blijven, handig als waterstandsklok aan de lader."),
            L("Toegankelijk: VoiceOver leest de grafiek voor, Audio Graphs laat hem horen en Stembediening werkt op naam. De tekst groeit mee en de lijnen zijn ook zonder kleur te onderscheiden."),
            L("In het Nederlands en het Engels, met een handleiding en uitleg over het getij achter de i-knop."),
            L("De laatste gegevens blijven bewaard, dus de grafiek staat er ook zonder internet. Geen account, geen reclame en geen tracking."),
        ]),
    ] }
}
