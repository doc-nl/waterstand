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
                            Text(model.station?.naam ?? "Meetpunt kiezen")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(Theme.text)
                            Text(model.autoStation
                                 ? (model.hasHome ? "automatisch, dichtstbij" : "automatisch, locatie onbekend")
                                 : "zelf gekozen \(Format.dot) tik om te wijzigen")
                                .font(.system(size: 14))
                                .foregroundColor(Theme.dim)
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 16)
                        .background(RoundedRectangle(cornerRadius: 24).fill(Theme.btn))
                    }
                    .buttonStyle(.plain)

                    StepperRow(name: "Uren terug", value: "\(model.hoursBack)") {
                        model.setWindow(AppModel.stepHours(model.hoursBack, $0), model.hoursAhead)
                    }
                    StepperRow(name: "Uren vooruit", value: "\(model.hoursAhead)") {
                        model.setWindow(model.hoursBack, AppModel.stepHours(model.hoursAhead, $0))
                    }
                    SegmentRow(name: "Alarm", options: ["Uit", "RWS", "Eigen"], selected: model.warnKind) {
                        model.setWarnKind($0)
                    }
                    if model.warnKind == 2 {
                        StepperRow(name: "Eigen grens", value: model.warnLabel) { model.stepCustom($0) }
                    }
                    centered(model.warnSub)

                    SegmentRow(name: "Nachtmodus", options: ["Uit", "Aan", "Auto"], selected: model.nightMode) {
                        model.setNightMode($0)
                    }
                    centered(model.nightMode == 1 ? "Altijd rood en gedimd"
                             : model.nightMode == 2 ? "Rood en gedimd als je telefoon op donker staat"
                             : "Gewone kleuren")

                    Toggle(isOn: Binding(get: { model.alatOn }, set: { model.alatOn = $0 })) {
                        Text("Hoogte t.o.v. ALAT (zeekaart)").font(.system(size: 16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small(alatText)
                    if model.alatOn && model.alatOffset != nil {
                        StepperRow(name: "Kaartdiepte", value: model.chartDepth == 0 ? "uit"
                                   : AppModel.meters(model.chartDepth)) { model.stepChartDepth($0) }
                        small("De diepte uit de zeekaart op jouw plek (negatief als het droogvalt). Onder de grafiek staat dan de echte waterdiepte: kaartdiepte plus de waterstand boven ALAT.")
                    }

                    Toggle(isOn: Binding(get: { model.extraOn }, set: { model.extraOn = $0 })) {
                        Text("Watertemperatuur en afvoer").font(.system(size: 16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small("Regel onder hoog- en laagwater: temperatuur van het dichtstbijzijnde meetpunt dat die meet, en de afvoer van Rijn (Lobith) en Maas (Megen). Tik erop voor meer.")

                    Toggle(isOn: Binding(get: { model.keepOn }, set: { model.keepOn = $0 })) {
                        Text("Scherm aan laten").font(.system(size: 16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small("Handig als vaste waterstandsklok aan de lader")

                    Text("Landen").font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.stn)
                        .padding(.top, 20)
                    small("Alleen van landen die aan staan worden meetpunten getoond en gegevens opgehaald.")
                    Toggle(isOn: Binding(get: { model.landOn(.nl) }, set: { model.setLand(.nl, $0) })) {
                        Text("Nederland").font(.system(size: 16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 4)
                    small("Rijkswaterstaat: \(Stations.nl.count) meetpunten, met verwachting en astronomisch getij")
                    Toggle(isOn: Binding(get: { model.landOn(.de) }, set: { model.setLand(.de, $0) })) {
                        Text("Duitsland").font(.system(size: 16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 4)
                    small(germanText)
                    Toggle(isOn: Binding(get: { model.landOn(.be) }, set: { model.setLand(.be, $0) })) {
                        Text("België").font(.system(size: 16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 4)
                    small("HIC (Waterbouwkundig Laboratorium): \(Hic.stations.count) getijpunten aan de kust en langs Zeeschelde, Durme, Nete, Dijle en Zenne, met verwachting en astronomisch getij. Hoogte in cm TAW (Belgisch peil, ongeveer 2,3 m onder NAP).")

                    Toggle(isOn: Binding(get: { model.showBare }, set: { model.showBare = $0 })) {
                        Text("Meetpunten met alleen een meting").font(.system(size: 16)).foregroundColor(Theme.stn)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    small("\(Stations.all.filter { !$0.full }.count) extra meetpunten op meren, kanalen en bij sluizen, zonder verwachting of getij")

                    small("Grafiek: sleep met één vinger de lijn naar een tijdstip, het grote getal loopt mee. Knijp met twee vingers om te zoomen en beweeg ze samen opzij om te schuiven. Dubbeltik of \u{21BA} Nu brengt je terug. Veeg over de naam of het getal voor het volgende of vorige meetpunt. Tik op de maan voor zon en maan.")
                        .padding(.top, 16)

                    NavigationLink {
                        InfoView(standalone: false)
                    } label: {
                        Label("Handleiding en uitleg over het getij", systemImage: "info.circle")
                            .font(.system(size: 16, weight: .medium))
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
                        Label("Wat is er nieuw in \(model.versionName)", systemImage: "sparkles")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Theme.meas)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 24).fill(Theme.btn))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 16)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Waterstand \(model.versionName)")
                        Text("Gemaakt door \(AppModel.maker), met Claude (Claude Opus 5.5, Anthropic)")
                        Text("Vrije software onder de GPL-3.0-licentie")
                        if model.landOn(.de) {
                            Link("Duitsland: PEGELONLINE (WSV), licentie DL-DE Zero 2.0", destination: Pegel.infoURL)
                                .foregroundColor(Theme.meas)
                        }
                        if model.landOn(.de) && Pegel.stations.contains(where: { $0.has(Stations.A) }) {
                            Link("Duits getij aan de kust: \(Bsh.bron), CC BY 4.0", destination: Bsh.infoURL)
                                .foregroundColor(Theme.meas)
                        }
                        if model.landOn(.be) {
                            Link("België: \(Hic.bron)", destination: Hic.infoURL)
                                .foregroundColor(Theme.meas)
                        }
                        Link(AppModel.repoURL.absoluteString.replacingOccurrences(of: "https://", with: ""),
                             destination: AppModel.repoURL)
                            .foregroundColor(Theme.meas)

                        Text("Bron: Rijkswaterstaat. Metingen, verwachtingen, astronomisch getij en meetpunten komen uit de "
                             + "Waterwebservices, de alarmgrenzen uit Waterinfo en de stroomverwachting van de vaarplanner uit "
                             + "RWSOS. Rijkswaterstaat stelt deze gegevens beschikbaar als open data. Deze app is niet van "
                             + "Rijkswaterstaat; kijk voor officiële informatie op waterinfo.rws.nl.")
                            .padding(.top, 10)
                        Link("Over deze gegevens: rijkswaterstaatdata.nl", destination: AppModel.rwsDataURL)
                            .foregroundColor(Theme.meas)
                        if model.alatOn {
                            Link("NAP\u{2013}ALAT: \(Alat.bron)", destination: Alat.infoURL)
                                .foregroundColor(Theme.meas)
                                .padding(.top, 6)
                        }
                        Text("Wind in de vaarplanner: Open-Meteo.com (CC BY 4.0)")
                            .padding(.top, 6)
                        Link("open-meteo.com", destination: AppModel.openMeteoURL)
                            .foregroundColor(Theme.meas)
                    }
                    .font(.system(size: 12))
                    .foregroundColor(Theme.dim)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .background(Theme.panel.ignoresSafeArea())
            .navigationTitle("Instellingen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        ChangelogView()
                    } label: {
                        Label("Nieuw", systemImage: "sparkles").labelStyle(.titleAndIcon)
                    }
                    .foregroundColor(Theme.meas)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klaar") { dismiss() }.foregroundColor(Theme.meas)
                }
            }
        }
        .tint(Theme.meas)
        .preferredColorScheme(.dark)
    }

    /// Uitleg onder de schakelaar ALAT, met de waarde bij het huidige meetpunt.
    private var alatText: String {
        let uitleg = "ALAT (vroeger LAT) is het laagste astronomische getij: daarop staan de dieptes in de zeekaarten. "
            + "Alleen bij \(Alat.napBovenAlat.count) getijmeetpunten aan zee, in de Wadden, Zeeland en de Nieuwe Waterweg."
        guard let st = model.station else { return uitleg }
        guard let o = model.alatOffset else { return uitleg + " Bij \(st.naam) blijft het \(st.eenheid)." }
        return uitleg + " Bij \(st.naam) ligt NAP \(o) cm boven ALAT."
    }

    private var germanText: String {
        if model.germanLoading { return "Lijst met Duitse meetpunten ophalen…" }
        if let e = model.germanError, Pegel.stations.isEmpty { return e }
        let n = Pegel.stations.count, v = Pegel.stations.filter { $0.has(Stations.V) }.count
        let a = Pegel.stations.filter { $0.has(Stations.A) }.count
        let lijst = n > 0 ? "\(n) meetpunten, \(v) met verwachting (Rijn, Elbe, Oder, Donau en de kust)"
                          : "Meetpunten van de Duitse waterwegen"
        let getij = a > 0 ? "\(a) aan de Noordzeekust en langs Elbe, Weser en Ems met astronomisch getij van het BSH (vanaf vandaag 9:00)"
                          : "astronomisch getij aan de Noordzeekust van het BSH"
        return "PEGELONLINE: \(lijst); \(getij). Stand op de peilschaal (cm pegel)."
    }

    private func centered(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 13))
            .foregroundColor(Theme.dim)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
    }

    private func small(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 13))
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
            Text(name).font(.system(size: 16)).foregroundColor(Theme.stn)
            Spacer()
            round(Format.minus) { step(-1) }
            Text(value)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Theme.text)
                .frame(width: 72)
            round("+") { step(1) }
        }
        .padding(.top, 14)
    }

    private func round(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 22))
                .foregroundColor(Theme.text)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Theme.btn))
        }
        .buttonStyle(.plain)
    }
}

/// Rij "naam  [Uit | RWS | Eigen]".
struct SegmentRow: View {
    let name: String
    let options: [String]
    let selected: Int
    let choose: (Int) -> Void

    var body: some View {
        HStack {
            Text(name).font(.system(size: 16)).foregroundColor(Theme.stn)
            Spacer()
            HStack(spacing: 6) {
                ForEach(options.indices, id: \.self) { i in
                    Button {
                        choose(i)
                    } label: {
                        Text(options[i])
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(Theme.text)
                            .frame(width: 64, height: 40)
                            .background(Capsule().fill(i == selected ? Color(hex: 0x0A6E9C) : Theme.btn))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(i == selected ? .isSelected : [])
                }
            }
        }
        .padding(.top, 16)
    }
}

/// "Wat is er nieuw": wijzigingen per versie, nieuwste eerst.
struct ChangelogView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Changelog.versions) { version in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Versie \(version.name)")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Theme.text)
                        ForEach(version.lines, id: \.self) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(Format.dot)
                                Text(line).fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.system(size: 14))
                            .foregroundColor(Theme.stn)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.panel.ignoresSafeArea())
        .navigationTitle("Wat is er nieuw")
        .navigationBarTitleDisplayMode(.inline)
    }
}
