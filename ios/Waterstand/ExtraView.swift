import SwiftUI

/// Details bij de regel met watertemperatuur en afvoer.
struct ExtraView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let e = model.extra {
                        tempBlock(e.temp)
                        ForEach(e.flows, id: \.river.code) { flowBlock($0) }
                        if e.flows.isEmpty { note("Afvoer van Rijn en Maas is nu niet beschikbaar.") }
                    } else {
                        note("Nog geen gegevens opgehaald.")
                    }
                    note("Afvoer is de hoeveelheid rivierwater die per seconde langskomt. Bij Lobith komt de Rijn Nederland binnen; bij Megen is de Maas al door Limburg en Brabant. Een hoge afvoer betekent hogere waterstanden langs de rivieren, en tot in de Biesbosch en rond Dordrecht vooral als dat samenvalt met hoog tij. Gemiddeld voert de Rijn bij Lobith zo'n 2.200 m³/s af, de Maas bij Megen zo'n 250 m³/s.")
                    note("Bron: Rijkswaterstaat (Waterwebservices), metingen en verwachting.")
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.panel.ignoresSafeArea())
            .navigationTitle("Temperatuur en afvoer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klaar") { dismiss() }.foregroundColor(Theme.meas)
                }
            }
        }
        .tint(Theme.meas)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func tempBlock(_ t: Extra.Temp?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            title("Watertemperatuur")
            if let t {
                big(Extra.celsius(t.value))
                line(t.km < 1 ? "gemeten bij \(t.place.naam)"
                     : "\(t.place.naam), \(Format.km(t.km)) km van \(model.station?.naam ?? "het meetpunt")")
                line("gemeten \(model.dayClock(t.time))")
                if let c = t.change24h {
                    let s = String(format: "%+.1f", c).replacingOccurrences(of: ".", with: ",")
                        .replacingOccurrences(of: "-", with: Format.minus)
                    line("\(s) °C t.o.v. 24 uur eerder")
                }
            } else {
                line("Geen meetpunt met watertemperatuur binnen \(Int(Extra.maxTempKm)) km.")
            }
        }
    }

    private func flowBlock(_ f: Extra.Flow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            title("Afvoer \(f.river.label) bij \(f.river.plaats)")
            big(Extra.flow(f.value) + " " + Extra.arrow(f.value, f.in24h))
            line("gemeten \(model.dayClock(f.time))")
            if let v = f.in24h { line("verwachting over 24 uur: \(Extra.flow(v))") }
            if let p = f.peak, let pt = f.peakTime, p > f.value * 1.05 {
                line("hoogste verwachting: \(Extra.flow(p)) \(model.dayClock(pt))")
            }
            if f.in24h == nil { line("geen verwachting beschikbaar") }
        }
    }

    private func title(_ s: String) -> some View {
        Text(s).font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.text)
    }

    private func big(_ s: String) -> some View {
        Text(s).font(.system(size: 34, weight: .black)).foregroundColor(Theme.meas)
    }

    private func line(_ s: String) -> some View {
        Text(s).font(.system(size: 15)).foregroundColor(Theme.stn).fixedSize(horizontal: false, vertical: true)
    }

    private func note(_ s: String) -> some View {
        Text(s).font(.system(size: 13)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
    }
}
