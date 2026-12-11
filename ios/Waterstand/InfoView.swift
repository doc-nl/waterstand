import SwiftUI

/// Informatiepagina: korte handleiding van de app en uitleg over het getij (eb en vloed, springtij
/// en doodtij, meting/verwachting/astronomisch, opzet, rivierafvoer en de agger).
/// Te openen met de i-knop onderaan het hoofdscherm en vanuit de instellingen.
struct InfoView: View {
    enum Tab: Int { case handleiding, getij }

    @State private var tab: Tab
    @Environment(\.dismiss) private var dismiss
    /// In een sheet met eigen Klaar-knop; vanuit de instellingen zit hij al in een NavigationStack.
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
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Klaar") { dismiss() }.foregroundColor(Theme.meas)
                        }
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
                    Text("Handleiding").tag(Tab.handleiding)
                    Text("Over het getij").tag(Tab.getij)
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
        .navigationTitle("Informatie")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Handleiding

    @ViewBuilder private var handleiding: some View {
        InfoSection("Het hoofdscherm", icon: "drop.fill") {
            Para("Bovenaan staat het meetpunt, standaard het dichtstbijzijnde meetpunt van Rijkswaterstaat met een meting. Daaronder de tijd van de laatste meting en, als een grens overschreden wordt, de melding.")
            Para("Het grote getal is de laatst gemeten waterstand in cm ten opzichte van NAP, met een pijl die laat zien of het water stijgt of daalt. Bij Belgische punten is het cm TAW, bij Duitse de stand op de peilschaal (cm pegel).")
            Para("Onder de grafiek staan het volgende hoog- en laagwater (HW en LW), en bij een agger ook het tweede laagwater. Daaronder, als je dat aan hebt staan, de watertemperatuur en de afvoer van Rijn en Maas.")
        }
        InfoSection("De lijnen in de grafiek", icon: "chart.xyaxis.line") {
            LegendRow(color: Theme.meas, dashed: false, name: "Gemeten",
                      text: "wat het water werkelijk deed.")
            LegendRow(color: Theme.fcst, dashed: false, name: "Verwacht",
                      text: "de verwachting van Rijkswaterstaat, met wind, luchtdruk en rivierafvoer erin.")
            LegendRow(color: Theme.astro, dashed: true, name: "Astronomisch",
                      text: "het getij alleen door maan en zon, zonder weer.")
            Para("De legenda boven de grafiek geeft de waarden op hetzelfde moment als het grote getal. \"Opzet\" is het verschil tussen gemeten en astronomisch: hoeveel het weer en de rivier het water op- of neerduwen.")
        }
        InfoSection("Bediening", icon: "hand.draw") {
            Bullet("Sleep met één vinger over de grafiek naar een tijdstip. Het grote getal en de legenda lopen mee, in de kleur van de lijn.")
            Bullet("Knijp met twee vingers om in of uit te zoomen, tot 48 uur terug en 48 uur vooruit. Beweeg twee vingers samen opzij om te schuiven.")
            Bullet("Dubbeltik op de grafiek of tik op \u{21BA} Nu om terug te gaan naar nu.")
            Bullet("Veeg over de naam of het grote getal naar links voor het volgende meetpunt (verder weg), naar rechts voor het vorige.")
            Bullet("Tik op een lange naam om hem door te laten schuiven. Houd de naam ingedrukt, of tik op de regel eronder, om een meetpunt te kiezen.")
            Bullet("Tik op de maan voor zon en maan: op- en ondergang, schemering, het getijverschil van vandaag en de komende vier weken, en wanneer het springtij en doodtij is.")
            Bullet("Tik op de regel met temperatuur en afvoer voor de details.")
        }
        InfoSection("Meetpunt kiezen", icon: "mappin.and.ellipse") {
            Para("In de lijst kun je zoeken en sorteren op naam of afstand. Rechtsboven schakel je naar de kaart: tik op een speld en dan op Kies. Kies je zelf een meetpunt, dan blijft dat staan; kies \"automatisch\" om weer het dichtstbijzijnde te volgen.")
            Para("In de instellingen zet je België en Duitsland aan of uit, en de meetpunten die alleen een meting hebben (meren, kanalen, sluizen).")
        }
        InfoSection("Knoppen onderaan", icon: "square.grid.2x2") {
            IconRow(icon: "arrow.clockwise", text: "Verversen. De app ververst ook vanzelf als hij open staat.")
            IconRow(icon: "sailboat.fill", text: "Stromingplanner (test): de beste vertrektijd tussen Dordrecht en de Kil, met stroom, wind, donker en de Prins Hendrikbrug.")
            IconRow(icon: "info.circle", text: "Deze informatie.")
            IconRow(icon: "gearshape.fill", text: "Instellingen.")
        }
        InfoSection("Instellingen", icon: "gearshape") {
            Bullet("Uren terug en vooruit: hoe ver de grafiek kijkt als je hem opent.")
            Bullet("Alarm: Uit, RWS (de grenzen van Rijkswaterstaat voor dit meetpunt: verlaagd, licht verhoogd, verhoogd, hoogwater en extreem) of Eigen (één grens die je zelf kiest). Voorbij een grens kleurt het vlak tussen lijn en grens.")
            Bullet("Hoogte t.o.v. ALAT: bij getijmeetpunten aan zee, in de Wadden, Zeeland en de Nieuwe Waterweg de waterstand boven ALAT, het vlak van de zeekaart, in plaats van NAP. Vul je de kaartdiepte van je plek in, dan zie je onder de grafiek de echte waterdiepte. De omrekening (van de Dienst der Hydrografie) is tot op ongeveer 30 cm nauwkeurig: houd altijd marge.")
            Bullet("Nachtmodus: rood en gedimd, altijd of alleen als je telefoon op donker staat.")
            Bullet("Scherm aan laten: handig als waterstandsklok aan de lader.")
        }
        InfoSection("Widgets", icon: "rectangle.3.group") {
            Para("Zet de waterstand op je beginscherm: houd het beginscherm ingedrukt, tik op + en zoek Waterstand. Per widget kies je het meetpunt en hoe ver de grafiek kijkt (houd de widget ingedrukt en kies Wijzig widget).")
        }
        InfoSection("Gegevens", icon: "antenna.radiowaves.left.and.right") {
            Para("Alle gegevens komen rechtstreeks van Rijkswaterstaat (Waterwebservices), en voor België en Duitsland van de HIC, PEGELONLINE en het BSH. Metingen zijn voorlopig en kunnen later nog worden gecorrigeerd. Gebruik de app niet als enige bron voor de veiligheid op het water.")
        }
    }

    // MARK: - Over het getij

    @ViewBuilder private var getij: some View {
        InfoSection("Eb en vloed", icon: "water.waves") {
            Para("De maan trekt aan het water van de oceanen. Aan de kant van de aarde die naar de maan gekeerd is ontstaat zo een bult water, en aan de andere kant ook een. De aarde draait daar onderdoor, dus komen er per dag (24 uur en 50 minuten) twee hoogwaters en twee laagwaters langs.")
            Para("Een getij duurt zo gemiddeld 12 uur en 25 minuten. Daardoor is het elke dag ongeveer 50 minuten later hoogwater dan de dag ervoor. Als het water stijgt heet dat vloed, als het zakt eb.")
            Para("Het getij komt vanuit de Atlantische Oceaan als een golf de Noordzee in en draait daar tegen de klok in rond. Daarom is het in Vlissingen eerder hoogwater dan in Hoek van Holland, en daar weer eerder dan in Den Helder en Delfzijl. Het verschil tussen hoog en laag (het tijverschil) is bij Vlissingen bijna 4 meter, bij Den Helder ruim 1 meter.")
        }
        InfoSection("Springtij en doodtij", icon: "moon.stars") {
            Para("Ook de zon trekt aan het water, maar minder dan half zo sterk als de maan. Bij nieuwe en volle maan staan zon en maan op één lijn en versterken ze elkaar: springtij, met hogere hoogwaters en lagere laagwaters. Bij eerste en laatste kwartier werken ze elkaar tegen: doodtij, met een klein tijverschil.")
            Para("Bij ons valt springtij zo'n twee à drie dagen na volle of nieuwe maan, omdat de getijgolf tijd nodig heeft om hier te komen. Op het maanscherm zie je de datum van springtij en doodtij voor jouw meetpunt, berekend uit het astronomisch getij van Rijkswaterstaat.")
        }
        InfoSection("Astronomisch, verwacht en gemeten", icon: "chart.xyaxis.line") {
            LegendRow(color: Theme.astro, dashed: true, name: "Astronomisch getij",
                      text: "jaren vooruit te berekenen uit de banen van maan en zon. Zo zou het water gaan zonder wind, luchtdruk en rivier.")
            LegendRow(color: Theme.fcst, dashed: false, name: "Verwachting",
                      text: "Rijkswaterstaat rekent met de weersverwachting en de afvoer van de rivieren uit wat het water echt gaat doen, ongeveer twee dagen vooruit.")
            LegendRow(color: Theme.meas, dashed: false, name: "Meting",
                      text: "wat het water werkelijk deed, elke tien minuten gemeten.")
        }
        InfoSection("Wind, luchtdruk en rivier", icon: "wind") {
            Para("Het verschil tussen meting en astronomisch heet opzet (of afzet als het water lager staat).")
            Bullet("Wind: een harde wind uit het noordwesten stuwt het Noordzeewater tegen de kust op. Bij storm kan het water meer dan 2 meter hoger komen dan het astronomisch getij. Oostenwind blaast het water juist weg: dan valt het laagwater extra laag.")
            Bullet("Luchtdruk: bij lage luchtdruk staat het water hoger, ongeveer 1 cm per hectopascal.")
            Bullet("Rivierafvoer: in de rivieren, zoals bij Dordrecht, komt er ook water van boven. Bij veel afvoer van Rijn en Maas staat het water hoger en is het getij kleiner; hoe verder landinwaarts, hoe meer de rivier het wint van het getij.")
            Para("Rond Dordrecht speelt ook de Maeslantkering mee: die gaat dicht bij een zware storm, en dan volgt het water binnen de kering het getij niet meer.")
        }
        InfoSection("Wat is een agger?", icon: "point.3.connected.trianglepath.dotted") {
            Para("Een agger is een dubbel laagwater (of dubbel hoogwater): het water zakt, stijgt een klein beetje, en zakt daarna nog een keer. Er zijn dan twee laagwaters kort na elkaar, met een paar uur ertussen.")
            AggerSketch()
                .frame(height: 120)
                .padding(.vertical, 10)
            Para("Het ontstaat doordat de getijgolf in de ondiepe Noordzee vervormt. Naast het gewone getij van twee keer per dag ontstaan dan kleinere getijden van vier en zes keer per dag. Waar die op een bepaalde manier samenvallen, krijgt de getijkromme een extra deuk rond laagwater.")
            Para("De bekendste agger is die van Hoek van Holland. Ook in de Nieuwe Waterweg en de Oude Maas zie je hem nog, langs de kust van Holland in mindere mate. Rond Den Helder kan juist het hoogwater een dubbele top hebben.")
            Para("Bij een agger toont de app bij LW het eerstvolgende laagwater, en zet het andere laagwater van die agger eronder: \"agger \(Format.dot) 2e laagwater\" met tijd en stand, of \"1e laagwater was\" als het eerste al voorbij is.")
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
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Theme.text)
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
            .font(.system(size: 15))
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
        .font(.system(size: 15))
        .foregroundColor(Theme.stn)
    }
}

private struct LegendRow: View {
    let color: Color
    let dashed: Bool
    let name: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Swatch(color: color, dashed: dashed)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            (Text(name).foregroundColor(color).fontWeight(.semibold) + Text(": " + text))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 15))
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
        .font(.system(size: 15))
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
            Text("blauw: met agger \(Format.dot) gestippeld: gewoon getij")
                .font(.system(size: 12))
                .foregroundColor(Theme.dim)
        }
        .accessibilityLabel("Schets van een getijkromme met twee laagwaters kort na elkaar")
    }
}
