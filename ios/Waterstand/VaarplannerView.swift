import SwiftUI

/// Toestand van de pagina Vaarplanner.
@MainActor
final class VaarplannerModel: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case vertrekken = "Vertrekken", aankomen = "Aankomen om"
        var id: String { rawValue }
    }

    @Published var direction = Vaarplanner.Direction.toKil { didSet { recompute() } }
    @Published var mode = Mode.vertrekken { didSet { recompute() } }
    @Published var target = Date().addingTimeInterval(4 * 3600) { didSet { recompute() } }
    @Published var selected: Int?  // vertrektijd van de gekozen tocht
    @Published private(set) var trips: [Vaarplanner.Trip] = []
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private(set) var data: Vaarplanner.Input?

    @Published var speedKmh = VaarplannerModel.load("vp_speed", 10.0) {
        didSet { UserDefaults.standard.set(speedKmh, forKey: "vp_speed"); recompute() }
    }
    @Published var boatHeight = VaarplannerModel.load("vp_height", 1.5) {
        didSet { UserDefaults.standard.set(boatHeight, forKey: "vp_height"); recompute() }
    }
    @Published var refLevel = VaarplannerModel.load("vp_ref", 1.97) {
        didSet { UserDefaults.standard.set(refLevel, forKey: "vp_ref"); recompute() }
    }

    nonisolated private static func load(_ key: String, _ def: Double) -> Double {
        UserDefaults.standard.object(forKey: key) as? Double ?? def
    }

    var settings: Vaarplanner.Settings {
        var s = Vaarplanner.Settings()
        s.speedKmh = speedKmh
        s.boatHeight = boatHeight
        s.refLevel = refLevel
        return s
    }

    func fetch() {
        if loading { return }
        loading = true
        error = nil
        Task {
            do {
                data = try await VaarplannerData.fetch(now: Int(Date().timeIntervalSince1970))
            } catch let e as VaarplannerData.FetchError {
                error = e.message
            } catch {
                self.error = error.localizedDescription
            }
            loading = false
            recompute()
        }
    }

    func recompute() {
        guard let data else { trips = []; return }
        let now = Int(Date().timeIntervalSince1970)
        trips = Vaarplanner.trips(data, settings, direction, from: now)
        selected = answer?.depart ?? trips.first?.depart
    }

    /// Het antwoord op de vraag: beste vertrek in de komende 24 uur, of laatste vertrek voor de aankomsttijd.
    var answer: Vaarplanner.Trip? {
        let now = Int(Date().timeIntervalSince1970)
        switch mode {
        case .vertrekken:
            return Vaarplanner.best(trips, from: now, to: now + 24 * 3600)
        case .aankomen:
            return Vaarplanner.latestDeparture(trips, arriveBy: Int(target.timeIntervalSince1970))
        }
    }

    var selectedTrip: Vaarplanner.Trip? {
        guard let selected else { return nil }
        return trips.first { $0.depart == selected }
    }
}

/// Pagina Vaarplanner: wanneer vertrekken van Dordrecht naar de Kilmonding (of terug), met stroom,
/// wind, donker en de Prins Hendrikbrug.
struct VaarplannerView: View {
    @StateObject private var vm = VaarplannerModel()
    @Environment(\.dismiss) private var dismiss
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Richting", selection: $vm.direction) {
                        Text("Naar de Kil").tag(Vaarplanner.Direction.toKil)
                        Text("Naar Dordrecht").tag(Vaarplanner.Direction.toDordrecht)
                    }
                    .pickerStyle(.segmented)
                    Text(vm.direction == .toKil
                         ? "Prins Clausbrug (Wantij) \u{2192} Kilmonding bij Bruggehof"
                         : "Kilmonding bij Bruggehof \u{2192} Prins Clausbrug (Wantij)")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.dim)

                    Picker("Vraag", selection: $vm.mode) {
                        ForEach(VaarplannerModel.Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if vm.mode == .aankomen {
                        DatePicker("Aankomen om", selection: $vm.target,
                                   in: Date()...Date().addingTimeInterval(5 * 86400))
                            .foregroundColor(Theme.text)
                    }

                    answerCard

                    if !vm.trips.isEmpty {
                        Text("Vaartijd per vertrektijd")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Theme.leg)
                        PlannerChart(trips: vm.trips, selected: $vm.selected)
                            .frame(height: 190)
                        legend
                    }

                    if let trip = vm.selectedTrip { tripDetail(trip) }

                    Text("Bronnen: stroomverwachting Rijkswaterstaat (RWSOS), waterstand Rijkswaterstaat, wind Open-Meteo. "
                         + "Lengtes van de trajecten zijn schattingen. Alleen een hulpmiddel: kijk zelf goed uit.")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.dim)
                        .padding(.top, 8)
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Vaarplanner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Sluiten") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { vm.fetch() } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Verversen")
                    Button { showSettings = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("Instellingen vaarplanner")
                }
            }
            .sheet(isPresented: $showSettings) { PlannerSettings(vm: vm) }
        }
        .preferredColorScheme(.dark)
        .onAppear { if vm.data == nil { vm.fetch() } }
    }

    // MARK: - Antwoord

    private var answerCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            if vm.loading && vm.data == nil {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Verwachting ophalen\u{2026}").foregroundColor(Theme.leg)
                }
            } else if let e = vm.error, vm.data == nil {
                Text("Ophalen mislukt: \(e)").foregroundColor(Theme.err)
            } else if let a = vm.answer {
                Text(vm.mode == .vertrekken ? "Beste vertrek (komende 24 uur)" : "Uiterlijk vertrekken")
                    .font(.system(size: 14))
                    .foregroundColor(Theme.dim)
                Text("\(PlannerFormat.dayClock(a.depart)) \u{2192} aankomst \(PlannerFormat.clock(a.arrive))")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(PlannerFormat.color(a.rating))
                Text("vaartijd \(PlannerFormat.duration(a.minutes))")
                    .foregroundColor(Theme.leg)
                ForEach(a.warnings, id: \.self) { w in
                    Label(w, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.warn)
                }
            } else if vm.data != nil {
                Text(vm.mode == .aankomen
                     ? "Geen tocht gevonden die op tijd aankomt binnen de verwachting."
                     : "Geen verwachting beschikbaar.")
                    .foregroundColor(Theme.warn)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem(Theme.up, "goed")
            legendItem(Theme.warn, "matig")
            legendItem(Theme.err, "afraden")
            legendItem(Color.white.opacity(0.12), "nacht")
        }
        .font(.system(size: 13))
        .foregroundColor(Theme.dim)
    }

    private func legendItem(_ c: Color, _ s: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 14, height: 8)
            Text(s)
        }
    }

    // MARK: - Gekozen tocht

    private func tripDetail(_ trip: Vaarplanner.Trip) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Vertrek \(PlannerFormat.dayClock(trip.depart)), aankomst \(PlannerFormat.clock(trip.arrive)) (\(PlannerFormat.duration(trip.minutes)))")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.text)
            ForEach(Array(trip.legs.enumerated()), id: \.offset) { _, leg in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(leg.segment.name).foregroundColor(Theme.text)
                        Text("\(PlannerFormat.clock(leg.start))\u{2013}\(PlannerFormat.clock(leg.end))")
                            .font(.system(size: 13))
                            .foregroundColor(Theme.dim)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(PlannerFormat.current(leg.along))
                            .foregroundColor(leg.along.map { $0 >= 0 ? Theme.up : Theme.err } ?? Theme.dim)
                        if let b = leg.windBft, let f = leg.windFrom {
                            Text("wind \(b) Bft \(Vaarplanner.compass(f))\(leg.windAgainst ? ", tegen stroom" : "")")
                                .font(.system(size: 13))
                                .foregroundColor(leg.windAgainst ? Theme.warn : Theme.dim)
                        }
                    }
                }
                .font(.system(size: 15))
                Divider().background(Theme.grid)
            }
            bridgeLine(trip)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
    }

    private func bridgeLine(_ trip: Vaarplanner.Trip) -> some View {
        var s = "Prins Hendrikbrug om \(PlannerFormat.clock(trip.bridgeTime)): "
        s += trip.bridgeOpen ? "draait op afroep" : "draait niet"
        if let c = trip.bridgeClearance {
            s += ", doorvaarthoogte dicht ca. " + String(format: "%.1f", c).replacingOccurrences(of: ".", with: ",") + " m"
        }
        return Text(s)
            .font(.system(size: 13))
            .foregroundColor(Theme.dim)
    }
}

/// Grafiek: vertrektijd (horizontaal) tegen vaartijd (verticaal), gekleurd naar beoordeling,
/// met de nacht grijs. Tik of sleep om een vertrektijd te kiezen.
struct PlannerChart: View {
    let trips: [Vaarplanner.Trip]
    @Binding var selected: Int?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let left: CGFloat = 34, bottom: CGFloat = 22
            let pw = w - left - 4, ph = h - bottom - 6
            let t0 = trips.first!.depart, t1 = max(trips.last!.depart, t0 + 600)
            let mins = trips.map(\.minutes)
            let lo = Double(max(0, (mins.min()! - 10) / 10 * 10)), hi = Double((mins.max()! + 19) / 10 * 10)
            let x = { (t: Int) -> CGFloat in left + CGFloat(Double(t - t0) / Double(t1 - t0)) * pw }
            let y = { (m: Int) -> CGFloat in 6 + ph - CGFloat((Double(m) - lo) / max(1, hi - lo)) * ph }
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    // nacht
                    var day = t0 - 86400
                    while day < t1 + 86400 {
                        let sun = Astro.sun(day, Vaarplanner.lat, Vaarplanner.lon)
                        if sun.rise > 0 && sun.set > 0 {
                            let nextSun = Astro.sun(day + 86400, Vaarplanner.lat, Vaarplanner.lon)
                            let a = max(t0, sun.set), b = min(t1, nextSun.rise > 0 ? nextSun.rise : sun.set + 15 * 3600)
                            if b > a {
                                ctx.fill(Path(CGRect(x: x(a), y: 6, width: x(b) - x(a), height: ph)),
                                         with: .color(.white.opacity(0.07)))
                            }
                        }
                        day += 86400
                    }
                    // rasterlijnen per 30 minuten vaartijd
                    var m = Int(lo)
                    while Double(m) <= hi {
                        if m % 30 == 0 {
                            var p = Path()
                            p.move(to: CGPoint(x: left, y: y(m)))
                            p.addLine(to: CGPoint(x: left + pw, y: y(m)))
                            ctx.stroke(p, with: .color(Theme.grid), lineWidth: 1)
                        }
                        m += 10
                    }
                    // lijn
                    for i in 1..<max(1, trips.count) {
                        let a = trips[i - 1], b = trips[i]
                        if b.depart - a.depart > 600 { continue }
                        var p = Path()
                        p.move(to: CGPoint(x: x(a.depart), y: y(a.minutes)))
                        p.addLine(to: CGPoint(x: x(b.depart), y: y(b.minutes)))
                        ctx.stroke(p, with: .color(PlannerFormat.color(max(a.rating, b.rating))), lineWidth: 3)
                    }
                    // gekozen vertrek
                    if let s = selected, let tr = trips.first(where: { $0.depart == s }) {
                        var p = Path()
                        p.move(to: CGPoint(x: x(s), y: 6))
                        p.addLine(to: CGPoint(x: x(s), y: 6 + ph))
                        ctx.stroke(p, with: .color(Theme.text.opacity(0.6)), lineWidth: 1)
                        ctx.fill(Path(ellipseIn: CGRect(x: x(s) - 5, y: y(tr.minutes) - 5, width: 10, height: 10)),
                                 with: .color(Theme.text))
                    }
                }
                // labels vaartijd
                ForEach(Array(stride(from: Int(lo), through: Int(hi), by: 10)).filter { $0 % 30 == 0 }, id: \.self) { m in
                    Text(PlannerFormat.shortDuration(m))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.dim)
                        .position(x: 16, y: y(m))
                }
                // labels tijd: middernacht en 12 uur
                ForEach(ticks(t0, t1), id: \.self) { t in
                    Text(PlannerFormat.tick(t))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.dim)
                        .position(x: x(t), y: h - 8)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                let f = Double((g.location.x - left) / pw)
                let t = t0 + Int(f * Double(t1 - t0))
                if let best = trips.min(by: { abs($0.depart - t) < abs($1.depart - t) }) { selected = best.depart }
            })
        }
    }

    private func ticks(_ t0: Int, _ t1: Int) -> [Int] {
        let cal = Calendar.current
        var d = cal.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(t0)))
        var out: [Int] = []
        while Int(d.timeIntervalSince1970) <= t1 {
            for h in [0, 12] {
                let t = Int(d.timeIntervalSince1970) + h * 3600
                if t >= t0 && t <= t1 { out.append(t) }
            }
            d = cal.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86400)
        }
        return out
    }
}

/// Instellingen van de vaarplanner.
struct PlannerSettings: View {
    @ObservedObject var vm: VaarplannerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("Snelheid door het water: \(PlannerFormat.dec(vm.speedKmh)) km/u",
                            value: $vm.speedKmh, in: 3...25, step: 0.5)
                } footer: {
                    Text("Een sleep lelievletten vaart ongeveer 10 km/u (rompsnelheid).")
                }
                Section {
                    Stepper("Hoogte boven water: \(PlannerFormat.dec(vm.boatHeight)) m",
                            value: $vm.boatHeight, in: 0.5...20, step: 0.1)
                    Stepper("Referentiepeil brug: NAP \(PlannerFormat.dec(vm.refLevel)) m",
                            value: $vm.refLevel, in: -1...3, step: 0.01)
                } header: {
                    Text("Prins Hendrikbrug")
                } footer: {
                    Text("Doorvaarthoogte dicht 4,2 m bij het referentiepeil (volgens Waterkaart NAP +1,97 m, nog te bevestigen). "
                         + "De planner rekent met de verwachte waterstand in Dordrecht. Bediening op afroep om xx:10 en xx:40, "
                         + "08:00\u{2013}12:00, 12:30\u{2013}18:00 en 18:30\u{2013}21:30.")
                }
                Section {
                    Text("Waarschuwing bij wind vanaf 4 Bft tegen de stroom in, of vanaf 5 Bft uit elke richting.")
                        .foregroundColor(Theme.dim)
                }
            }
            .navigationTitle("Instellingen vaarplanner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Klaar") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}

enum PlannerFormat {
    static func clock(_ t: Int) -> String { Format.clock(t) }

    static func dayClock(_ t: Int) -> String { "\(Format.weekday(t)) \(Format.clock(t))" }

    static func duration(_ m: Int) -> String {
        m >= 60 ? "\(m / 60) u \(String(format: "%02d", m % 60))" : "\(m) min"
    }

    static func shortDuration(_ m: Int) -> String {
        m % 60 == 0 ? "\(m / 60)u" : "\(m / 60):\(String(format: "%02d", m % 60))"
    }

    static func tick(_ t: Int) -> String {
        Format.clock(t) == "00:00" ? Format.weekday(t) : "12"
    }

    static func dec(_ v: Double) -> String {
        let s = v == v.rounded() ? String(format: "%.0f", v)
            : abs(v * 10 - (v * 10).rounded()) < 0.001 ? String(format: "%.1f", v) : String(format: "%.2f", v)
        return s.replacingOccurrences(of: ".", with: ",")
    }

    /// "1,2 kn mee" of "0,8 kn tegen".
    static func current(_ along: Double?) -> String {
        guard let a = along else { return "stroom onbekend" }
        let kn = abs(a) * 1.943844
        if kn < 0.1 { return "geen stroom" }
        return String(format: "%.1f", kn).replacingOccurrences(of: ".", with: ",") + " kn " + (a >= 0 ? "mee" : "tegen")
    }

    static func color(_ r: Vaarplanner.Rating) -> Color {
        switch r {
        case .good: return Theme.up
        case .fair: return Theme.warn
        case .poor: return Theme.err
        }
    }
}
