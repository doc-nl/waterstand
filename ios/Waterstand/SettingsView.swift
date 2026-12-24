import SwiftUI

/// Instellingen: meetpunt, venster van de grafiek, alarm, scherm aan, meetpunten met alleen een
/// meting, en onderaan versie, maker, licentie en bron.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    NavigationLink {
                        StationPickerView(standalone: false)
                    } label: {
                        VStack(spacing: 4) {
                            Text(model.station?.naam ?? L("Meetpunt kiezen"))
                                .font(.app(17, weight: .medium))
                                .foregroundColor(Theme.text)
                            Text(model.autoStation
                                 ? (model.hasHome ? L("automatisch, dichtstbij") : L("automatisch, locatie onbekend"))
                                 : L("zelf gekozen · tik om te wijzigen"))
                                .font(.app(14))
                                .foregroundColor(Theme.dim)
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 16)
                        .background(RoundedRectangle(cornerRadius: 24).fill(Theme.btn))
                    }
                    .buttonStyle(.plain)

                    StepperRow(name: L("Uren terug"), value: "\(model.hoursBack)") {
                        model.setWindow(AppModel.stepHours(model.hoursBack, $0), model.hoursAhead)
                    }
                    StepperRow(name: L("Uren vooruit"), value: "\(model.hoursAhead)") {
                        model.setWindow(model.hoursBack, AppModel.stepHours(model.hoursAhead, $0))
                    }
                    SegmentRow(name: L("Alarm"), options: [L("Uit"), L("RWS"), L("Eigen")], selected: model.warnKind) {
                        model.setWarnKind($0)
                    }
                    if model.warnKind == 2 {
                        StepperRow(name: L("Eigen grens"), value: model.warnLabel) { model.stepCustom($0) }
                    }
                    centered(model.warnSub)

                    if model.warnKind != 0 {
                        Toggle(isOn: Binding(get: { model.meldingOn }, set: { model.setMelding($0) })) {
                            Text(L("Melding bij grens")).font(.app(16)).foregroundColor(Theme.stn)
                        }
                        .padding(.top, 16)
                        .padding(.bottom, 4)
                        small(L("Een pushmelding als de meting of de verwachting van Rijkswaterstaat voorbij een grens gaat, ook als de app dicht is. Voor het meetpunt dat de app het laatst toonde."))
                        if model.meldingOn {
                            StepperRow(name: L("Van tevoren"), value: model.meldingVoorafLabel) { model.stepMeldingVooraf($0) }
                        }
                    }

                    SegmentRow(name: L("Nachtmodus"), options: [L("Uit"), L("Aan"), L("Auto")], selected: model.nightMode) {
                        model.setNightMode($0)
                    }
                    centered(model.nightMode == 1 ? L("Altijd rood en gedimd")
                             : model.nightMode == 2 ? L("Rood en gedimd als je telefoon op donker staat")
                             : L("Gewone kleuren"))

                    SegmentRow(name: L("Taal"), options: [L("Auto")] + Taal.allCases.map { $0.rawValue.uppercased() },
                               selected: model.taalKeuze) {
                        model.setTaal($0)
                    }
                    centered(model.taalKeuze == 0 ? L("Volgt de taal van je telefoon ({0})", Taal.toestel.naam)
                             : Taal.huidig.naam)

                    Toggle(isOn: Binding(get: { model.alatOn }, set: { model.alatOn = $0 })) {
                        Text(L("Hoogte t.o.v. ALAT (zeekaart)")).font(.app(16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small(alatText)
                    if model.alatOn && model.alatOffset != nil {
                        StepperRow(name: L("Kaartdiepte"), value: model.chartDepth == 0 ? L("uit")
                                   : AppModel.meters(model.chartDepth)) { model.stepChartDepth($0) }
                        small(L("De diepte uit de zeekaart op jouw locatie (negatief als het droogvalt). Onder de grafiek staat dan de echte waterdiepte: kaartdiepte plus de waterstand boven ALAT."))
                    }

                    Toggle(isOn: Binding(get: { model.tempOn }, set: { model.tempOn = $0 })) {
                        Text(L("Watertemperatuur")).font(.app(16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small(L("Onder hoog- en laagwater: de temperatuur van het dichtstbijzijnde meetpunt"))

                    Toggle(isOn: Binding(get: { model.flowOn }, set: { model.flowOn = $0 })) {
                        Text(L("Rivierafvoer")).font(.app(16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small(L("Onder hoog- en laagwater: de afvoer van Rijn en Maas"))

                    Toggle(isOn: Binding(get: { model.windOn }, set: { model.windOn = $0 })) {
                        Text(L("Wind")).font(.app(16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small(L("Onder hoog- en laagwater: windkracht en -richting bij het meetpunt, met stoten (Open-Meteo)"))

                    Toggle(isOn: Binding(get: { model.keepOn }, set: { model.keepOn = $0 })) {
                        Text(L("Scherm aan laten")).font(.app(16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small(L("Handig als vaste waterstandsklok aan de lader"))

                    Text(L("Landen")).font(.app(16, weight: .semibold)).foregroundColor(Theme.stn)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 20)
                    small(L("Alleen van landen die aan staan worden meetpunten getoond en gegevens opgehaald."))
                    Toggle(isOn: Binding(get: { model.landOn(.nl) }, set: { model.setLand(.nl, $0) })) {
                        Text(L("Nederland")).font(.app(16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 4)
                    small(L("Rijkswaterstaat: {0} meetpunten met verwachting, getij of op zee", Stations.nl.filter(\.full).count))
                    Toggle(isOn: Binding(get: { model.landOn(.de) }, set: { model.setLand(.de, $0) })) {
                        Text(L("Duitsland")).font(.app(16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 4)
                    small(germanText)
                    Toggle(isOn: Binding(get: { model.landOn(.be) }, set: { model.setLand(.be, $0) })) {
                        Text(L("België")).font(.app(16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 4)
                    small(L("HIC (Waterbouwkundig Laboratorium): {0} meetpunten met getij aan de kust en langs Zeeschelde, Durme, Nete, Dijle en Zenne, met verwachting en astronomisch getij. Hoogte in cm TAW (Belgisch peil, ongeveer 2,3 m onder NAP).", Hic.stations.count))

                    Toggle(isOn: Binding(get: { model.showBare }, set: { model.showBare = $0 })) {
                        Text(L("Meetpunten met alleen een meting")).font(.app(16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small(L("{0} extra meetpunten op meren, kanalen en bij sluizen, zonder verwachting of getij", Stations.all.filter { !$0.full }.count))

                    small(L("Grafiek: tik op een tijdstip of sleep de lijn er met één vinger naartoe, het grote getal loopt mee. Knijp met twee vingers om te zoomen en beweeg ze samen opzij om te schuiven. Dubbeltik of ↺ Nu brengt je terug. Veeg over de naam of het getal voor het volgende of vorige meetpunt. Tik op de maan voor zon en maan."))
                        .padding(.top, 16)

                    NavigationLink {
                        InfoView(standalone: false)
                    } label: {
                        Label(L("Handleiding en uitleg over het getij"), systemImage: "info.circle")
                            .font(.app(16, weight: .medium))
                            .foregroundColor(Theme.meas)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 24).fill(Theme.btn))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 16)

                    NavigationLink {
                        ChangelogView()
                    } label: {
                        Label(L("Over versie {0}", model.versionName), systemImage: "sparkles")
                            .font(.app(16, weight: .medium))
                            .foregroundColor(Theme.meas)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 24).fill(Theme.btn))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 16)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Waterstand \(model.versionName)")
                        Text(L("Gemaakt door {0}, met Claude (Claude Opus 5.5 en 5.6, Anthropic)", AppModel.maker))
                        Text(L("Vrije software onder de GPL-3.0-licentie"))
                        if model.landOn(.de) {
                            Link(L("Duitsland: PEGELONLINE (WSV), licentie DL-DE Zero 2.0"), destination: Pegel.infoURL)
                                .foregroundColor(Theme.meas).underline()
                        }
                        if model.landOn(.de) && Pegel.stations.contains(where: { $0.has(Stations.A) }) {
                            Link(L("Duits getij aan de kust: {0}, CC BY 4.0", Bsh.bron), destination: Bsh.infoURL)
                                .foregroundColor(Theme.meas).underline()
                        }
                        if model.landOn(.be) {
                            Link(L("België: {0}", Hic.bron), destination: Hic.infoURL)
                                .foregroundColor(Theme.meas).underline()
                        }
                        Link(AppModel.repoURL.absoluteString.replacingOccurrences(of: "https://", with: ""),
                             destination: AppModel.repoURL)
                            .foregroundColor(Theme.meas).underline()

                        Text(L("Bron: Rijkswaterstaat. Metingen, verwachtingen, astronomisch getij en meetpunten komen uit de Waterwebservices en de alarmgrenzen uit Waterinfo. Rijkswaterstaat stelt deze gegevens beschikbaar als open data. Deze app is niet van Rijkswaterstaat; kijk voor officiële informatie op waterinfo.rws.nl."))
                            .padding(.top, 10)
                        Link(L("Over deze gegevens: rijkswaterstaatdata.nl"), destination: AppModel.rwsDataURL)
                            .foregroundColor(Theme.meas).underline()
                        if model.alatOn {
                            Link("NAP\u{2013}ALAT: " + L(Alat.bron), destination: Alat.infoURL)
                                .foregroundColor(Theme.meas).underline()
                                .padding(.top, 6)
                        }
                        Text(L("Wind bij het meetpunt: weerdata door Open-Meteo.com (CC BY 4.0)"))
                            .padding(.top, 6)
                        Link("open-meteo.com", destination: AppModel.openMeteoURL)
                            .foregroundColor(Theme.meas).underline()
                    }
                    .font(.app(12))
                    .foregroundColor(Theme.dim)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .background(Theme.panel.ignoresSafeArea())
            .navigationTitle(L("Instellingen"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        ChangelogView()
                    } label: {
                        Text(L("Versie"))
                    }
                    .foregroundColor(Theme.meas)
                }
                SluitToolbarItem { dismiss() }
            }
        }
        .tint(Theme.meas)
        .preferredColorScheme(.dark)
    }

    /// Uitleg onder de schakelaar ALAT, met de waarde bij het huidige meetpunt.
    private var alatText: String {
        let uitleg = L("ALAT (vroeger LAT) is het laagste astronomische getij: daarop staan de dieptes in de zeekaarten. Alleen bij {0} meetpunten aan getijwater: aan zee, in de Wadden, Zeeland, de Nieuwe Waterweg en op de rivieren tot Dordrecht en Schoonhoven.", Alat.napBovenAlat.count)
        guard let st = model.station else { return uitleg }
        guard let o = model.alatOffset else { return uitleg + " " + L("Bij {0} blijft het {1}.", st.naam, st.eenheid) }
        return uitleg + " " + L("Bij {0} ligt NAP {1} cm boven ALAT.", st.naam, o)
    }

    private var germanText: String {
        if model.germanLoading { return L("Lijst met Duitse meetpunten ophalen…") }
        if let e = model.germanError, Pegel.stations.isEmpty { return e }
        let n = Pegel.stations.count, v = Pegel.stations.filter { $0.has(Stations.V) }.count
        let a = Pegel.stations.filter { $0.has(Stations.A) }.count
        let lijst = n > 0 ? L("{0} meetpunten, {1} met verwachting (Rijn, Elbe, Oder, Donau en de kust)", n, v)
                          : L("Meetpunten van de Duitse waterwegen")
        let getij = a > 0 ? L("{0} aan de Noordzeekust en langs Elbe, Weser en Ems met astronomisch getij van het BSH (vanaf vandaag 9:00)", a)
                          : L("astronomisch getij aan de Noordzeekust van het BSH")
        return L("PEGELONLINE: {0}; {1}. Stand op de peilschaal (cm pegel).", lijst, getij)
    }

    private func centered(_ s: String) -> some View {
        Text(s)
            .font(.app(13))
            .foregroundColor(Theme.dim)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
    }

    private func small(_ s: String) -> some View {
        Text(s)
            .font(.app(13))
            .foregroundColor(Theme.dim)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Rij "naam  [−]  waarde  [+]".
struct StepperRow: View {
    let name: String
    let value: String
    let step: (Int) -> Void

    var body: some View {
        HStack {
            Text(name).font(.app(16)).foregroundColor(Theme.stn)
            Spacer()
            round(Format.minus, L("{0}: minder", name), L("minder")) { step(-1) }
            Text(value)
                .font(.app(22, weight: .bold))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: 72)
            round("+", L("{0}: meer", name), L("meer")) { step(1) }
        }
        .padding(.top, 14)
    }

    /// Knop met een teken; `naam` ("Uren terug: meer") zegt bij welke instelling hij hoort.
    private func round(_ label: String, _ naam: String, _ kort: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.app(22))
                .foregroundColor(Theme.text)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Theme.btn))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(naam)
        .accessibilityValue(value)
        .accessibilityInputLabels([naam, name + " " + kort, label])
    }
}

/// Rij "naam  [Uit | RWS | Eigen]".
struct SegmentRow: View {
    let name: String
    let options: [String]
    let selected: Int
    let choose: (Int) -> Void

    var body: some View {
        // Naam ernaast als die op één regel past, anders erboven (smal scherm, grotere tekst)
        ViewThatFits(in: .horizontal) {
            HStack {
                naam
                Spacer()
                knoppen
            }
            VStack(alignment: .leading, spacing: 8) {
                naam
                knoppen
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 16)
    }

    private var naam: some View {
        Text(name).font(.app(16)).foregroundColor(Theme.stn)
    }

    private var knoppen: some View {
        HStack(spacing: 6) {
            ForEach(options.indices, id: \.self) { i in
                Button {
                    choose(i)
                } label: {
                    Text(options[i])
                        .font(.app(15, weight: .medium))
                        .foregroundColor(Theme.text)
                        .frame(width: 64, height: 40)
                        .background(Capsule().fill(i == selected ? Color(hex: 0x0A6E9C) : Theme.btn))
                        // Rand om de keuze: niet alleen een andere vulkleur
                        .overlay(Capsule().strokeBorder(i == selected ? Theme.meas : Color.clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(i == selected ? .isSelected : [])
                .accessibilityInputLabels([options[i], name + " " + options[i]])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }
}

/// "Over deze versie": wat de app kan, en later de wijzigingen per versie, nieuwste eerst.
struct ChangelogView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Changelog.versions) { version in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("Versie {0}", version.name))
                            .font(.app(16, weight: .semibold))
                            .foregroundColor(Theme.text)
                            .accessibilityAddTraits(.isHeader)
                        if let intro = version.intro {
                            Text(intro)
                                .font(.app(14))
                                .foregroundColor(Theme.stn)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(version.lines, id: \.self) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(Format.dot)
                                Text(line).fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.app(14))
                            .foregroundColor(Theme.stn)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.panel.ignoresSafeArea())
        .navigationTitle(L("Over deze versie"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
