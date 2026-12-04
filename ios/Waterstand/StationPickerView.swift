import SwiftUI

/// Meetpunt kiezen: automatisch (dichtstbijzijnde) of een vast meetpunt, op afstand of op naam,
/// met zoeken. Werkt als los venster en als pagina in de instellingen.
struct StationPickerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    /// Als los venster (met Annuleren); false als pagina in de instellingen.
    let standalone: Bool

    init(standalone: Bool = true) {
        self.standalone = standalone
    }

    private var byName: Bool { !model.hasHome || model.sortByName }

    private var list: [Stations.Station] {
        var l = Stations.all.filter { $0.full || model.showBare || $0 === model.station }
        let q = search.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            l = l.filter {
                $0.naam.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
        if byName {
            // "'s-Hertogenbosch" sorteert onder de H
            func key(_ s: Stations.Station) -> String { s.naam.hasPrefix("'s-") ? String(s.naam.dropFirst(3)) : s.naam }
            l.sort {
                key($0).compare(key($1), options: [.caseInsensitive, .diacriticInsensitive],
                                locale: Locale(identifier: "nl_NL")) == .orderedAscending
            }
        } else {
            let lat = model.homeLat, lon = model.homeLon
            l.sort { Stations.distanceKm(lat, lon, $0) < Stations.distanceKm(lat, lon, $1) }
        }
        return l
    }

    var body: some View {
        List {
            if search.isEmpty {
                Button {
                    model.select(nil)
                    dismiss()
                } label: {
                    row(model.hasHome
                        ? "Automatisch: dichtstbijzijnde (\(Stations.nearest(model.homeLat, model.homeLon, includeBare: model.showBare)?.naam ?? "?"))"
                        : "Automatisch: dichtstbijzijnde (locatie nodig)",
                        sub: nil, selected: model.autoStation)
                }
                .listRowBackground(Theme.panel)
            }
            ForEach(list) { s in
                Button {
                    model.select(s)
                    dismiss()
                } label: {
                    let km = model.hasHome ? Format.km(Stations.distanceKm(model.homeLat, model.homeLon, s)) + " km" : nil
                    let sub = [km, s.full ? nil : "alleen meting"].compactMap { $0 }.joined(separator: "  \(Format.dot)  ")
                    row(s.naam, sub: sub.isEmpty ? nil : sub, selected: !model.autoStation && s === model.station)
                }
                .listRowBackground(Theme.panel)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.panel.ignoresSafeArea())
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Zoek meetpunt")
        .navigationTitle(byName ? "Meetpunt (op naam)" : "Meetpunt (op afstand)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.hasHome {
                ToolbarItem(placement: .primaryAction) {
                    Button(byName ? "Op afstand" : "Op naam") { model.sortByName.toggle() }
                }
            }
            if standalone {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleren") { dismiss() }
                }
            }
        }
        .tint(Theme.meas)
    }

    private func row(_ title: String, sub: String?, selected: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 16)).foregroundColor(Theme.text)
                if let sub {
                    Text(sub).font(.system(size: 13)).foregroundColor(Theme.dim)
                }
            }
            Spacer()
            if selected {
                Image(systemName: "checkmark").foregroundColor(Theme.meas)
            }
        }
        .contentShape(Rectangle())
    }
}
