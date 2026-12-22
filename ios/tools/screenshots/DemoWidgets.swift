import SwiftUI
import WidgetKit

/// Toont de echte widgetweergaven (WaterstandWidget/Views.swift, door screenshots.sh hierheen gekopieerd)
/// op ware grootte onder elkaar, met de gegevens van het demotijdstip. Alleen voor schermafdrukken.
struct DemoWidgets: View {
    @State private var entries: [String: WaterEntry] = [:]
    private static let codes = ["hoekvanholland", "vlissingen", "harlingen.waddenzee", "dordrecht.oudemaas.benedenmerwede"]
    private let klein: CGFloat = 170, tussen: CGFloat = 20

    var body: some View {
        GeometryReader { geo in
            let breed = 2 * klein + tussen
            let schaal = max(1, min(geo.size.width * 0.8 / breed, geo.size.height * 0.92 / 800))
            ZStack {
                LinearGradient(colors: [Color(red: 0.10, green: 0.30, blue: 0.42), Color(red: 0.03, green: 0.10, blue: 0.17)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                VStack(spacing: tussen) {
                    Text(Taal.huidig == .en ? "Home Screen widgets" : "Widgets voor je beginscherm")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.white)
                    HStack(spacing: tussen) {
                        widget(0, klein) { GetalView(entry: $0) }
                        widget(0, klein) { KleineGrafiekView(entry: $0) }
                    }
                    widget(1, breed) { BreedView(entry: $0) }
                    HStack(spacing: tussen) {
                        widget(2, klein) { KleineGrafiekView(entry: $0) }
                        widget(3, klein) { GetalView(entry: $0) }
                    }
                    widget(3, breed) { BreedView(entry: $0) }
                }
                .scaleEffect(schaal)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .task {
            for c in Self.codes {
                guard let st = Stations.find(c),
                      let r = try? await Rws.fetchWithFallback(st, auto: false, lat: .nan, lon: .nan, now: Demo.nowS)
                else { continue }
                entries[c] = WaterEntry(date: Demo.now, station: r.station, data: r.data)
            }
        }
    }

    @ViewBuilder
    private func widget(_ i: Int, _ w: CGFloat, @ViewBuilder _ inhoud: (WaterEntry) -> some View) -> some View {
        ZStack {
            Theme.bg
            if let e = entries[Self.codes[i]] { inhoud(e).padding(16) }
        }
        .frame(width: w, height: klein)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// Zelfde velden als WaterEntry in Provider.swift; die hangt aan AppIntents en kan niet in de app zelf.
struct WaterEntry {
    let date: Date
    let station: Stations.Station?
    let data: WaterData?
    var melding: String?
    var venster = Venster()

    var now: Int { Int(date.timeIntervalSince1970) }
}

/// Standaardvenster van een nieuwe widget (Bereik.los in Instellingen.swift).
struct Venster {
    func uren(breed: Bool) -> (terug: Int, vooruit: Int) { (6, 12) }
}
