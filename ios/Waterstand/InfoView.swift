import SwiftUI

/// Informatiepagina: korte handleiding van de app en uitleg over het getij (eb en vloed, springtij
/// en doodtij, meting/verwachting/astronomisch, opzet, rivierafvoer en de agger).
/// Te openen met de i-knop onderaan het hoofdscherm en vanuit de instellingen.
struct InfoView: View {
    enum Tab: Int { case handleiding, getij }

    @State private var tab: Tab
    @Environment(\.dismiss) private var dismiss
    /// In een sheet met eigen sluitkruisje; vanuit de instellingen zit hij al in een NavigationStack.
    private let standalone: Bool

    init(start: Tab = .handleiding, standalone: Bool = true) {
        _tab = State(initialValue: start)
        self.standalone = standalone
    }

    var body: some View {
        if standalone {
            NavigationStack {
                content
                    .toolbar {
                        SluitToolbarItem { dismiss() }
                    }
            }
            .tint(Theme.meas)
            .preferredColorScheme(.dark)
        } else {
            content
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Picker("", selection: $tab) {
                    Text(L("Handleiding")).tag(Tab.handleiding)
                    Text(L("Over het getij")).tag(Tab.getij)
                }
                .pickerStyle(.segmented)
                .padding(.bottom, 8)

                if tab == .handleiding { handleiding } else { getij }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.panel.ignoresSafeArea())
        .navigationTitle(L("Informatie"))
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Handleiding

    @ViewBuilder private var handleiding: some View {
        InfoSection(L("Het hoofdscherm"), icon: "drop.fill") {
            Para(L("Bovenaan staat het meetpunt, standaard het dichtstbijzijnde meetpunt van Rijkswaterstaat met een meting. Daaronder de tijd van de laatste meting en, als een grens overschreden wordt, de melding."))
            Para(L("Het grote getal is de laatst gemeten waterstand in cm ten opzichte van NAP, met een pijl die laat zien of het water stijgt of daalt. Bij Belgische punten is het cm TAW, bij Duitse de stand op de peilschaal (cm pegel), op zee cm MSL."))
            Para(L("Onder de grafiek staan het volgende hoog- en laagwater (HW en LW), met de dag ervoor als het niet vandaag is (\"za 02:20\"), en bij een agger ook het tweede laagwater. Daaronder, als je dat aan hebt staan, de watertemperatuur, de wind bij het meetpunt en de afvoer van Rijn en Maas."))
            Para(L("De wind staat er als richting en windkracht in Beaufort, met een pijl waar de wind heen waait (zoals op een weerkaart). Zijn de stoten minstens 2 Beaufort harder, dan staan die erbij. Het is de verwachting van het weermodel voor de plek van het meetpunt (Open-Meteo), geen meting."))
        }
        InfoSection(L("De lijnen in de grafiek"), icon: "chart.xyaxis.line") {
            LegendRow(color: Theme.meas, lijn: .vol, name: L("Gemeten"),
                      text: L("wat het water werkelijk deed."))
            LegendRow(color: Theme.fcst, lijn: .dun, name: L("Verwacht"),
                      text: L("de verwachting van Rijkswaterstaat, met wind, luchtdruk en rivierafvoer erin."))
            LegendRow(color: Theme.astro, lijn: .stippels, name: L("Astronomisch"),
                      text: L("het getij alleen door maan en zon, zonder weer."))
            Para(L("De legenda boven de grafiek geeft de waarden op hetzelfde moment als het grote getal. \"Opzet\" is het verschil tussen gemeten en astronomisch: hoeveel het weer en de rivier het water op- of neerduwen."))
        }
        InfoSection(L("Bediening"), icon: "hand.draw") {
            Bullet(L("Tik in de grafiek op een tijdstip, of sleep er met één vinger naartoe. Het grote getal en de legenda lopen mee, in de kleur van de lijn."))
            Bullet(L("Knijp met twee vingers om in of uit te zoomen, tot 48 uur terug en 48 uur vooruit. Beweeg twee vingers samen opzij om te schuiven."))
            Bullet(L("Dubbeltik op de grafiek of tik op ↺ Nu om terug te gaan naar nu. Lang drukken op de grafiek opent de instellingen."))
            Bullet(L("Veeg over de naam of het grote getal naar links voor het volgende meetpunt (verder weg), naar rechts voor het vorige."))
            Bullet(L("Tik op een lange naam om hem door te laten schuiven. Houd de naam ingedrukt, of tik op de regel eronder, om een meetpunt te kiezen."))
            Bullet(L("Tik op de maan voor zon en maan: op- en ondergang, schemering, de getijklok, het getijverschil van vandaag en de komende vier weken, en wanneer het springtij en doodtij is."))
            Bullet(L("Tik op de regel met temperatuur, wind en afvoer voor de details, met de wind voor de komende uren."))
            Bullet(L("Sluit een scherm met het kruisje rechtsboven."))
        }
        InfoSection(L("Toegankelijkheid"), icon: "accessibility") {
            Bullet(L("VoiceOver leest het grote getal, hoog- en laagwater en de grafiek voor. Op de grafiek veeg je omhoog of omlaag om door de tijd te gaan; met de acties (veeg omhoog of omlaag nadat je Acties in de rotor kiest) zoom je in of uit, schuif je eerder of later, of ga je terug naar nu."))
            Bullet(L("Met Grafiekdetails in de rotor hoor je de lijnen als toonhoogte (Audio Graphs)."))
            Bullet(L("Op de naam en het grote getal zijn Volgend meetpunt en Vorig meetpunt acties, in plaats van vegen."))
            Bullet(L("Met Stembediening werkt elke knop op naam, zoals \"Tik op Getijkalender\" of \"Tik op Nu\". Zeg \"Toon namen\" om alle namen te zien. Voor de grafiek zeg je \"Toon acties voor Grafiek\"."))
            Bullet(L("De lijnen verschillen ook zonder kleur: gemeten is een dikke lijn, verwacht een dunne en astronomisch een gestreepte."))
            Bullet(L("Staat Verminder beweging aan, dan schuift er niets: een lange naam staat op twee regels en de grafiek springt meteen naar de nieuwe schaal."))
            Bullet(L("De tekst volgt de Tekstgrootte van je telefoon. Op het hoofdscherm, het maanscherm en de getijkalender groeit hij beperkt mee, zodat alles blijft passen."))
        }
        InfoSection(L("Siri"), icon: "mic.fill") {
            Para(L("Vraag het aan Siri zonder de app te openen: \"Wat is de waterstand\", \"Wanneer is het hoogwater volgens Waterstand\" of \"Wanneer is het laagwater volgens Waterstand\". Siri zegt het antwoord voor het meetpunt het dichtst bij waar je nu bent."))
            Para(L("Liever een eigen zin, zoals \"Wanneer is het hoogwater\"? Maak in de Opdrachten-app een opdracht met de actie Hoogwater van Waterstand en geef de opdracht die naam."))
        }
        InfoSection(L("Meetpunt kiezen"), icon: "mappin.and.ellipse") {
            Para(L("In de lijst kun je zoeken en sorteren op naam of afstand. Rechtsboven schakel je tussen lijst en kaart; de app onthoudt wat je het laatst gebruikte. Op de kaart tik je op een speld en dan op Kies. Kies je zelf een meetpunt, dan blijft dat staan; kies \"automatisch\" (of het locatiepijltje rechtsonder op de kaart) om weer het dichtstbijzijnde te volgen."))
            Para(L("In de instellingen zet je België en Duitsland aan of uit, en de meetpunten die alleen een meting hebben (meren, kanalen, sluizen)."))
        }
        InfoSection(L("Knoppen onderaan"), icon: "square.grid.2x2") {
            IconRow(icon: "arrow.clockwise", text: L("Verversen. De app ververst ook vanzelf als hij open staat."))
            IconRow(icon: "sailboat.fill", text: L("Stromingplanner (test): de beste vertrektijd tussen Dordrecht en de Kil, met stroom, wind, donker en de Prins Hendrikbrug."))
            IconRow(icon: "calendar", text: L("Getijkalender: hoog- en laagwater op elke dag die je kiest."))
            IconRow(icon: "info.circle", text: L("Deze informatie."))
            IconRow(icon: "gearshape.fill", text: L("Instellingen."))
        }
        InfoSection(L("Getijkalender"), icon: "calendar") {
            Para(L("Met de kalenderknop onderaan, of vanaf het maanscherm, open je de getijkalender van je meetpunt. Per dag zie je laagwater links en hoogwater rechts, met tijd en hoogte, een staafje voor het getijverschil, de maanfasen en S voor springtij en D voor doodtij (hoe die bepaald worden staat bij Over het getij)."))
            Bullet(L("Tik bovenin op de maand om een datum te kiezen. Veeg over de kalender, of tik op de pijltjes, voor de vorige of volgende maand."))
            Bullet(L("Tik op de naam van het meetpunt om in de kalender een ander meetpunt te kiezen. De gekozen datum blijft staan, en de app schakelt ook naar dat meetpunt."))
            Bullet(L("Tik op een dag voor de dagkaart met hoog- en laagwater en het getijverschil."))
            Bullet(L("Met Dag bekijken zie je de getijlijn van die dag en zon en maan op en onder. Veeg of tik op de pijltjes voor de vorige of volgende dag."))
            Para(L("De kalender toont het astronomisch getij van Rijkswaterstaat, nu tot en met eind 2027: alleen de invloed van zon en maan. Wind en rivierafvoer kunnen de echte waterstand tientallen centimeters hoger of lager maken."))
        }
        InfoSection(L("Stromingplanner (test)"), icon: "sailboat") {
            Para(L("Met het bootje onderaan reken je uit wanneer je het best vaart tussen de Prins Clausbrug (Wantij) in Dordrecht en de Kilmonding bij Bruggehof, met de stroming mee."))
            Bullet(L("Kies de richting (naar de Kil of naar Dordrecht) en of je wilt vertrekken of op een bepaalde tijd wilt aankomen."))
            Bullet(L("In de instellingen van de planner stel je je snelheid door het water in (km/u of knopen) en de hoogte van je boot boven water, voor de Prins Hendrikbrug."))
            Bullet(L("De planner rekent met de stroomverwachting van Rijkswaterstaat, de wind, het donker en de bedieningstijden en doorvaarthoogte van de brug. Groen is goed, oranje matig, rood raadt hij af."))
            Para(L("Het is nog een testfunctie: de uitkomst is een hulpmiddel, kijk altijd zelf goed uit."))
        }
        InfoSection(L("Instellingen"), icon: "gearshape") {
            Bullet(L("Uren terug en vooruit: hoe ver de grafiek kijkt als je hem opent."))
            Bullet(L("Alarm: Uit, RWS (de grenzen van Rijkswaterstaat voor dit meetpunt: verlaagd, licht verhoogd, verhoogd, hoogwater en extreem) of Eigen (één grens die je zelf kiest). Voorbij een grens kleurt het vlak tussen lijn en grens."))
            Bullet(L("Hoogte t.o.v. ALAT: bij meetpunten aan zee, in de Wadden, Zeeland, de Nieuwe Waterweg en op de rivieren tot Dordrecht en Schoonhoven de waterstand boven ALAT, het vlak van de zeekaart, in plaats van NAP. Vul je de kaartdiepte van je plek in, dan zie je onder de grafiek de echte waterdiepte. Het geldt ook in de getijkalender en de widgets. De omrekening (van de Dienst der Hydrografie) is tot op ongeveer 30 cm nauwkeurig: houd altijd marge."))
            Bullet(L("Melding bij grens: een pushmelding als het water een grens passeert, eventueel tot 3 uur van tevoren (zie hieronder)."))
            Bullet(L("Watertemperatuur, Rivierafvoer en Wind: elk apart aan of uit in de regel onder hoog- en laagwater."))
            Bullet(L("Nachtmodus: rood en gedimd, altijd of alleen als je telefoon op donker staat."))
            Bullet(L("Scherm aan laten: handig als waterstandsklok aan de lader."))
            Bullet(L("Taal: Auto volgt de taal van je telefoon; of kies zelf Nederlands of Engels."))
            Bullet(L("Wat is er nieuw: per versie wat er veranderd is."))
        }
        InfoSection(L("Melding bij grens"), icon: "bell.badge") {
            Para(L("Zet bij een alarm (RWS of Eigen) Melding bij grens aan en je krijgt een pushmelding zodra de meting of de verwachting van Rijkswaterstaat voorbij een grens gaat, ook als de app dicht is. Met Van tevoren komt de melding tot 3 uur eerder. Elke keer dat het water een grens passeert krijg je één melding, voor het meetpunt dat de app het laatst toonde."))
            Para(L("Er is geen server: de app plant de meldingen zelf in op basis van de laatst opgehaalde verwachting, en ververst die af en toe op de achtergrond. Hoe vaak bepaalt je telefoon zelf; heb je de app lang niet geopend of in de batterijbesparing, dan kan een melding te laat komen of op een oudere verwachting zijn gebaseerd. Vertrouw er dus niet blind op."))
        }
        InfoSection(L("Widgets"), icon: "rectangle.3.group") {
            Para(L("Zet de waterstand op je beginscherm: houd het beginscherm ingedrukt, tik op + en zoek Waterstand. Per widget kies je het meetpunt en, los van elkaar, hoeveel uur de grafiek terug (3 tot 24) en vooruit (6 tot 48) kijkt (houd de widget ingedrukt en kies Wijzig widget)."))
            Para(L("Tik op de widget om de app op dat meetpunt te openen. Een driehoekje en een gekleurd getal betekenen dat een grens van Rijkswaterstaat gehaald is."))
        }
        InfoSection(L("Gegevens"), icon: "antenna.radiowaves.left.and.right") {
            Para(L("Alle gegevens komen rechtstreeks van Rijkswaterstaat (Waterwebservices), en voor België en Duitsland van de HIC, PEGELONLINE en het BSH. De wind komt van Open-Meteo. Metingen zijn voorlopig en kunnen later nog worden gecorrigeerd. Gebruik de app niet als enige bron voor de veiligheid op het water."))
            Para(L("De app bewaart de laatste gegevens per meetpunt, zodat de grafiek meteen staat, ook zonder internet. Is de laatste meting ouder dan 25 minuten, dan staat bovenaan in geel van wanneer hij is en hoe oud."))
        }
        InfoSection(L("Privacy"), icon: "hand.raised") {
            Para(L("Geen account, geen reclame en geen tracking. Je locatie blijft op je telefoon en dient alleen om het dichtstbijzijnde meetpunt te kiezen. De diensten waar de app gegevens ophaalt, krijgen alleen te zien welk meetpunt of gebied je bekijkt en, zoals bij elke verbinding, je IP-adres."))
            Link(L("Privacyverklaring"), destination: AppModel.privacyURL)
                .font(.app(15))
                .foregroundColor(Theme.meas)
                .underline()
        }
    }

    // MARK: - Over het getij

    @ViewBuilder private var getij: some View {
        InfoSection(L("Eb en vloed"), icon: "water.waves") {
            Para(L("De maan trekt aan het water van de oceanen. Aan de kant van de aarde die naar de maan gekeerd is ontstaat zo een bult water, en aan de andere kant ook een. De aarde draait daar onderdoor, dus komen er per dag (24 uur en 50 minuten) twee hoogwaters en twee laagwaters langs."))
            Para(L("Een getij duurt zo gemiddeld 12 uur en 25 minuten. Daardoor is het elke dag ongeveer 50 minuten later hoogwater dan de dag ervoor. Als het water stijgt heet dat vloed, als het zakt eb."))
            Para(L("Het getij komt vanuit de Atlantische Oceaan als een golf de Noordzee in en draait daar tegen de klok in rond. Daarom is het in Vlissingen eerder hoogwater dan in Hoek van Holland, en daar weer eerder dan in Den Helder en Delfzijl. Het verschil tussen hoog en laag (het getijverschil) is bij Vlissingen bijna 4 meter, bij Den Helder ruim 1 meter."))
        }
        InfoSection(L("Springtij en doodtij"), icon: "moon.stars") {
            Para(L("Ook de zon trekt aan het water, maar minder dan half zo sterk als de maan. Bij nieuwe en volle maan staan zon en maan op één lijn en versterken ze elkaar: springtij, met hogere hoogwaters en lagere laagwaters. Bij eerste en laatste kwartier werken ze elkaar tegen: doodtij, met een klein tijverschil."))
            Para(L("Bij ons valt springtij zo'n twee à drie dagen na volle of nieuwe maan, omdat de getijgolf tijd nodig heeft om hier te komen. De app rekent het per meetpunt uit het astronomisch getij van Rijkswaterstaat: springtij is de dag met het grootste getijverschil (hoogwater min laagwater) vanaf nieuwe of volle maan en de vier dagen erna, doodtij de dag met het kleinste getijverschil vanaf eerste of laatste kwartier en de vier dagen erna. Een agger, een dubbel laagwater of een dubbele hoogwatertop telt daarbij één keer. Zo staan ze op het maanscherm, onder het maantje en in de getijkalender (S en D)."))
        }
        InfoSection(L("Astronomisch, verwacht en gemeten"), icon: "chart.xyaxis.line") {
            LegendRow(color: Theme.astro, lijn: .stippels, name: L("Astronomisch getij"),
                      text: L("jaren vooruit te berekenen uit de banen van maan en zon. Zo zou het water gaan zonder wind of luchtdruk en met een voor de periode normale afvoer van een rivier."))
            LegendRow(color: Theme.fcst, lijn: .dun, name: L("Verwachting"),
                      text: L("Rijkswaterstaat rekent met de weersverwachting en de afvoer van de rivieren uit wat het water echt gaat doen, ongeveer twee dagen vooruit."))
            LegendRow(color: Theme.meas, lijn: .vol, name: L("Meting"),
                      text: L("wat het water werkelijk deed, elke tien minuten gemeten."))
        }
        InfoSection(L("Wind, luchtdruk en rivier"), icon: "wind") {
            Para(L("Het verschil tussen meting en astronomisch heet opzet (of afzet als het water lager staat)."))
            Bullet(L("Wind: een harde wind uit het noordwesten stuwt het Noordzeewater tegen de kust op. Bij storm kan het water meer dan 2 meter hoger komen dan het astronomisch getij. Oostenwind blaast het water juist weg: dan valt het laagwater extra laag."))
            Bullet(L("Luchtdruk: bij lage luchtdruk staat het water hoger, ongeveer 1 cm per hectopascal."))
            Bullet(L("Rivierafvoer: in de rivieren, zoals bij Dordrecht, komt er ook water van boven. Bij veel afvoer van Rijn en Maas staat het water hoger en is het getij kleiner; hoe verder landinwaarts, hoe meer de rivier het wint van het getij."))
        }
        InfoSection(L("Wat is een agger?"), icon: "point.3.connected.trianglepath.dotted") {
            Para(L("Een agger is een dubbel laagwater (of dubbel hoogwater): het water zakt, stijgt een klein beetje, en zakt daarna nog een keer. Er zijn dan twee laagwaters kort na elkaar, met een paar uur ertussen."))
            AggerSketch()
                .frame(height: 120)
                .padding(.vertical, 10)
            Para(L("Het ontstaat doordat de getijgolf in de ondiepe Noordzee vervormt. Naast het gewone getij van twee keer per dag ontstaan dan kleinere getijden van vier en zes keer per dag. Waar die op een bepaalde manier samenvallen, krijgt de getijkromme een extra deuk rond laagwater."))
            Para(L("De bekendste agger is die van Hoek van Holland. Ook in de Nieuwe Waterweg en de Oude Maas zie je hem nog, langs de kust van Holland in mindere mate. Rond Den Helder kan juist het hoogwater een dubbele top hebben."))
            Para(L("Bij een agger toont de app bij LW het eerstvolgende laagwater, en zet het andere laagwater van die agger eronder: \"agger · 2e laagwater\" met tijd en stand, of \"1e laagwater was\" als het eerste al voorbij is."))
        }
    }
}

// MARK: - Bouwstenen

private struct InfoSection<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: Content

    init(_ title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.app(18, weight: .semibold))
                .foregroundColor(Theme.text)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(.top, 20)
    }
}

private struct Para: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.app(15))
            .foregroundColor(Theme.stn)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Bullet: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Format.dot).foregroundColor(Theme.dim)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.app(15))
        .foregroundColor(Theme.stn)
    }
}

private struct LegendRow: View {
    let color: Color
    let lijn: Lijn
    let name: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Swatch(color: color, lijn: lijn)
                .frame(width: 25, alignment: .leading)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            (Text(name).foregroundColor(color).fontWeight(.semibold) + Text(": " + text))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.app(15))
        .foregroundColor(Theme.stn)
    }
}

private struct IconRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(Theme.gear)
                .frame(width: 24)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.app(15))
        .foregroundColor(Theme.stn)
    }
}

/// Schets van een getijkromme met een agger: twee laagwaters kort na elkaar, vergeleken met
/// een gewoon getij (gestippeld).
private struct AggerSketch: View {
    /// Getij met een kwart- en zesdedaagse component, zoals bij Hoek van Holland (vorm, geen echte waarden).
    private static func agger(_ x: Double) -> Double {
        let w = 2 * Double.pi * x
        return cos(w) + 0.35 * cos(2 * w + 0.3) - 0.1 * cos(3 * w)
    }

    var body: some View {
        Canvas { ctx, size in
            let n = 200, span = 1.6  // een kleine twee getijden in beeld
            func pt(_ i: Int, _ f: (Double) -> Double) -> CGPoint {
                let x = Double(i) / Double(n)
                let y = f(x * span - 0.1)
                return CGPoint(x: x * size.width, y: size.height * (0.5 - y * 0.32))
            }
            var plain = Path(), real = Path()
            for i in 0...n {
                let p = pt(i) { cos(2 * Double.pi * $0) }, q = pt(i, Self.agger)
                if i == 0 { plain.move(to: p); real.move(to: q) } else { plain.addLine(to: p); real.addLine(to: q) }
            }
            ctx.stroke(plain, with: .color(Theme.astro), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            ctx.stroke(real, with: .color(Theme.meas), lineWidth: 2.5)
            // Twee laagwaters markeren
            var lows: [CGPoint] = []
            for i in 1..<n {
                let a = pt(i - 1, Self.agger), b = pt(i, Self.agger), c = pt(i + 1, Self.agger)
                if b.y > a.y && b.y >= c.y { lows.append(b) }
            }
            for p in lows {
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(Theme.text))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text(L("blauw: met agger · gestippeld: gewoon getij"))
                .font(.app(12))
                .foregroundColor(Theme.dim)
        }
        .accessibilityLabel(L("Schets van een getijkromme met twee laagwaters kort na elkaar"))
    }
}
