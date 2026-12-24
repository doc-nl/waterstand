import CoreLocation
import SwiftUI

/// Meetpunt kiezen: automatisch (dichtstbijzijnde) of een vast meetpunt, op afstand of op naam,
/// met zoeken, of op de kaart. Werkt als los venster en als pagina in de instellingen.
struct StationPickerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    /// Kaart in plaats van lijst (onthouden).
    @AppStorage("pickerMap") private var showMap = false
    /// Als los venster (met sluitkruisje); false als pagina in de instellingen.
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
                    || ($0.water?.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil)
            }
        }
        if byName {
            // "'s-Hertogenbosch" sorteert onder de H
            func key(_ s: Stations.Station) -> String { s.naam.hasPrefix("'s-") ? String(s.naam.dropFirst(3)) : s.naam }
            l.sort {
                key($0).compare(key($1), options: [.caseInsensitive, .diacriticInsensitive],
                                locale: Taal.huidig.locale) == .orderedAscending
            }
        } else {
            let lat = model.homeLat, lon = model.homeLon
            l.sort { Stations.distanceKm(lat, lon, $0) < Stations.distanceKm(lat, lon, $1) }
        }
        return l
    }

    /// Rechtsonder op de kaart: terug naar automatisch, het meetpunt het dichtst bij je locatie.
    private var autoButton: some View {
        Button {
            model.select(nil)
            dismiss()
        } label: {
            Image(systemName: model.autoStation ? "location.fill" : "location")
                .font(.app(20, weight: .semibold))
                .foregroundColor(Theme.meas)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Theme.panel.opacity(0.95)))
                .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 16)
        .padding(.bottom, 24)
        .accessibilityLabel(L("Automatisch: dichtstbijzijnde meetpunt"))
    }

    var body: some View {
        Group {
            if showMap {
                StationMapView(stations: list, selected: model.autoStation ? nil : model.station,
                               home: model.hasHome ? CLLocationCoordinate2D(latitude: model.homeLat, longitude: model.homeLon) : nil,
                               subtitle: { sub($0) }, onPick: { s in
                                   model.select(s)
                                   dismiss()
                               })
                    .ignoresSafeArea(edges: .bottom)
                    .overlay(alignment: .bottomTrailing) { autoButton }
            } else {
                listView
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(L("Zoek meetpunt")))
        .navigationTitle(showMap ? L("Meetpunt op de kaart") : L("Meetpunt"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if model.hasHome && !showMap {
                    Button(byName ? L("Op afstand") : L("Op naam")) { model.sortByName.toggle() }
                }
                Button {
                    showMap.toggle()
                } label: {
                    Image(systemName: showMap ? "list.bullet" : "map")
                }
                .accessibilityLabel(showMap ? L("Lijst") : L("Kaart"))
            }
            if standalone {
                SluitToolbarItem { dismiss() }
            }
        }
        .tint(Theme.meas)
    }

    /// Tweede regel: afstand, land en water, en "alleen meting".
    private func sub(_ s: Stations.Station) -> String? {
        let km = model.hasHome ? Format.km(Stations.distanceKm(model.homeLat, model.homeLon, s)) + " km" : nil
        let waar = s.land == .nl ? nil : [s.land.naam, s.water].compactMap { $0 }.joined(separator: ", ")
        let wat: String?
        if !s.full { wat = L("alleen meting") }
        else if s.has(Stations.M) { wat = L("op zee, cm t.o.v. gemiddeld zeeniveau") }
        else if s.land != .de { wat = nil }
        else {
            let heeft = [s.has(Stations.V) ? L("verwachting") : nil, s.has(Stations.A) ? L("getij") : nil].compactMap { $0 }
            wat = heeft.isEmpty ? nil : L("met {0}", heeft.joined(separator: " " + L("en") + " "))
        }
        let r = [km, waar, wat].compactMap { $0 }.joined(separator: "  \(Format.dot)  ")
        return r.isEmpty ? nil : r
    }

    private var listView: some View {
        List {
            if search.isEmpty {
                Button {
                    model.select(nil)
                    dismiss()
                } label: {
                    row(model.hasHome
                        ? L("Automatisch: dichtstbijzijnde ({0})", Stations.nearest(model.homeLat, model.homeLon, includeBare: model.showBare)?.naam ?? "?")
                        : L("Automatisch: dichtstbijzijnde (locatie nodig)"),
                        sub: nil, selected: model.autoStation)
                }
                .listRowBackground(Theme.panel)
            }
            if list.isEmpty {
                Text(L("Geen meetpunt gevonden"))
                    .font(.app(16)).foregroundColor(Theme.dim)
                    .listRowBackground(Theme.panel)
            }
            ForEach(list) { s in
                Button {
                    model.select(s)
                    dismiss()
                } label: {
                    row(s.naam, sub: sub(s), selected: !model.autoStation && s === model.station)
                }
                .listRowBackground(Theme.panel)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.panel.ignoresSafeArea())
    }

    private func row(_ title: String, sub: String?, selected: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(16)).foregroundColor(Theme.text)
                if let sub {
                    Text(sub).font(.app(13)).foregroundColor(Theme.dim)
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
