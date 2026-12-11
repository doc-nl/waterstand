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

    /// Eenheid voor vaarsnelheid en stroom: km/u (standaard) of knopen.
    @Published var knots = UserDefaults.standard.bool(forKey: "vp_knots") {
        didSet { UserDefaults.standard.set(knots, forKey: "vp_knots") }
    }

    /// Vaarsnelheid in de gekozen eenheid; intern blijft het km/u.
    var speedShown: Double {
        get { knots ? (speedKmh / PlannerFormat.kmhPerKnot * 10).rounded() / 10 : speedKmh }
        set { speedKmh = knots ? newValue * PlannerFormat.kmhPerKnot : newValue }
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

    /// Beste tocht helemaal bij daglicht, als het beste vertrek (deels) in het donker valt.
    var daylightAlternative: Vaarplanner.Trip? {
        guard mode == .vertrekken, let a = answer, a.dark else { return nil }
        let now = Int(Date().timeIntervalSince1970)
        return Vaarplanner.best(trips, from: now, to: now + 24 * 3600, daylightOnly: true)
    }

    /// "Even snel tussen 08:40 en 09:30" als het dal breder is dan één vertrektijd.
    func window(_ t: Vaarplanner.Trip, daylightOnly: Bool = false) -> String? {
        let pool = trips.filter { !daylightOnly || !$0.dark }
        let run = Vaarplanner.plateau(pool, around: t)
        guard let first = run.first, let last = run.last, last.depart > first.depart else { return nil }
        var s = "Even snel tussen \(PlannerFormat.clock(first.depart)) en \(PlannerFormat.clock(last.depart))"
        if daylightOnly, Vaarplanner.justAfterSunrise(first.depart) { s += " (vanaf zonsopkomst)" }
        return s
    }

    var selectedTrip: Vaarplanner.Trip? {
        guard let selected else { return nil }
        return trips.first { $0.depart == selected }
    }
}

/// Pagina Stromingplanner (voorheen Vaarplanner): wanneer vertrekken van Dordrecht naar de Kilmonding (of terug), met stroom,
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
                        Text("Vaartijd per vertrektijd (knijp om te zoomen)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Theme.leg)
                        PlannerChart(trips: vm.trips, selected: $vm.selected)
                            .frame(height: 190)
                        legend
                    }

                    if let trip = vm.selectedTrip { tripDetail(trip) }

                    // Markdown-links; Open-Meteo vraagt een vermelding met link bij de getoonde data (CC BY 4.0)
                    // Eén letterlijke string, anders leest SwiftUI de Markdown niet
                    Text("Bronnen: [stroomverwachting Rijkswaterstaat (RWSOS)](https://rwsos.rws.nl/viewer/map/rmm/stroming), waterstand Rijkswaterstaat, [weerdata door Open-Meteo.com](https://open-meteo.com/).")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.dim)
                        .tint(Theme.meas)
                        .padding(.top, 8)
                    Text("Kleur: groen tot 20 minuten langer dan de snelste tocht in de komende 48 uur, oranje tot 45 minuten "
                         + "of wind tegen stroom, rood daarboven, bij 5 Bft of meer, of bij een dichte brug. "
                         + "Lengtes van de trajecten zijn schattingen. Alleen een hulpmiddel: kijk zelf goed uit.")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.dim)
                        .padding(.top, 8)
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Stromingplanner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Titel met klein "test" eronder: "Stromingplanner (test)" past niet tussen de knoppen.
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text("Stromingplanner").font(.headline)
                        Text("test").font(.caption2).foregroundColor(Theme.dim)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Stromingplanner (test)")
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Sluiten") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { vm.fetch() } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Verversen")
                    Button { showSettings = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("Instellingen stromingplanner")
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
                if vm.mode == .vertrekken, let r = vm.window(a) {
                    Text(r)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.dim)
                }
                ForEach(a.warnings, id: \.self) { w in
                    Label(w, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.warn)
                }
                if let d = vm.daylightAlternative {
                    Button {
                        vm.selected = d.depart
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Bij daglicht: \(PlannerFormat.dayClock(d.depart)) \u{2192} \(PlannerFormat.clock(d.arrive)) (\(PlannerFormat.duration(d.minutes)))")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(PlannerFormat.color(d.rating))
                            if let r = vm.window(d, daylightOnly: true) {
                                Text(r)
                                    .font(.system(size: 13))
                                    .foregroundColor(Theme.dim)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            } else if vm.data != nil {
                Text(vm.mode == .aankomen
                     ? "Geen tocht gevonden die op tijd aankomt binnen de verwachting."
                     : "Geen verwachting beschikbaar.")
                    .foregroundColor(Theme.warn)
            }
            ForEach(vm.data?.notes ?? [], id: \.self) { n in
                Label(n, systemImage: "info.circle")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.dim)
                    .padding(.top, 2)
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
                        Text(PlannerFormat.current(leg.along, knots: vm.knots))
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
            if let d = vm.data,
               let w = Vaarplanner.wantijAt(d, vm.direction == .toKil ? trip.depart : trip.arrive) {
                Text(w)
                    .font(.system(size: 13))
                    .foregroundColor(Theme.dim)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
    }

    private func bridgeLine(_ trip: Vaarplanner.Trip) -> some View {
        var s = "Prins Hendrikbrug om \(PlannerFormat.clock(trip.bridgeTime)): "
        s += trip.bridgeOpen ? "draait op afroep" : "draait niet"
        if let c = trip.bridgeClearance {
            s += ", doorvaarthoogte dicht (indicatief) ca. " + String(format: "%.1f", c).replacingOccurrences(of: ".", with: ",") + " m"
        }
        return Text(s)
            .font(.system(size: 13))
            .foregroundColor(Theme.dim)
    }
}

/// Grafiek: vertrektijd (horizontaal) tegen vaartijd (verticaal), gekleurd naar beoordeling,
/// met de nacht grijs. Tik of sleep om een vertrektijd te kiezen; knijp om te zoomen (6 tot 48 uur).
/// Sleep je tegen de rand van een ingezoomde grafiek, dan schuift het venster mee.
struct PlannerChart: View {
    let trips: [Vaarplanner.Trip]
    @Binding var selected: Int?

    @State private var spanH = Double(Vaarplanner.horizonHours)
    @State private var startOffset = 0  // seconden vanaf de eerste vertrektijd
    @State private var lastMagnification = 1.0

    static let minSpanH = 6.0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let left: CGFloat = 34, bottom: CGFloat = 22
            let pw = w - left - 4, ph = h - bottom - 6
            let first = trips.first!.depart, lastT = max(trips.last!.depart, first + 600)
            let fullSpan = lastT - first
            let span = min(fullSpan, Int(spanH * 3600))
            let t0 = first + max(0, min(startOffset, fullSpan - span)), t1 = t0 + max(600, span)
            let visible = trips.filter { $0.depart >= t0 - 600 && $0.depart <= t1 + 600 }
            let mins = (visible.isEmpty ? trips : visible).map(\.minutes)
            let lo = Double(max(0, (mins.min()! - 10) / 10 * 10)), hi = Double((mins.max()! + 19) / 10 * 10)
            let x = { (t: Int) -> CGFloat in left + CGFloat(Double(t - t0) / Double(t1 - t0)) * pw }
            let y = { (m: Int) -> CGFloat in 6 + ph - CGFloat((Double(m) - lo) / max(1, hi - lo)) * ph }
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    ctx.clip(to: Path(CGRect(x: left, y: 0, width: pw, height: h)))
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
                    for i in 1..<max(1, visible.count) {
                        let a = visible[i - 1], b = visible[i]
                        if b.depart - a.depart > 600 { continue }
                        var p = Path()
                        p.move(to: CGPoint(x: x(a.depart), y: y(a.minutes)))
                        p.addLine(to: CGPoint(x: x(b.depart), y: y(b.minutes)))
                        ctx.stroke(p, with: .color(PlannerFormat.color(max(a.rating, b.rating))), lineWidth: 3)
                    }
                    // gekozen vertrek
                    if let s = selected, let tr = trips.first(where: { $0.depart == s }), s >= t0, s <= t1 {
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
                // labels tijd
                ForEach(ticks(t0, t1), id: \.self) { t in
                    Text(PlannerFormat.tick(t, every: tickStep(t1 - t0)))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.dim)
                        .position(x: x(t), y: h - 8)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                // tegen de rand slepen schuift een ingezoomd venster mee
                let edge: CGFloat = 16
                if span < fullSpan {
                    let step = max(600, span / 40)
                    if g.location.x < left + edge { startOffset = max(0, (t0 - first) - step) }
                    if g.location.x > left + pw - edge { startOffset = min(fullSpan - span, (t0 - first) + step) }
                }
                let f = Double(max(0, min(pw, g.location.x - left)) / pw)
                let t = t0 + Int(f * Double(t1 - t0))
                if let best = trips.min(by: { abs($0.depart - t) < abs($1.depart - t) }) { selected = best.depart }
            }.simultaneously(with: MagnifyGesture().onChanged { v in
                let factor = Double(v.magnification) / lastMagnification
                lastMagnification = Double(v.magnification)
                let maxH = Double(fullSpan) / 3600
                let newSpanH = max(min(PlannerChart.minSpanH, maxH), min(maxH, Double(span) / 3600 / factor))
                // zoom rond de gekozen vertrektijd, anders rond het midden
                let focus = selected ?? (t0 + span / 2)
                let k = newSpanH * 3600 / Double(max(1, span))
                let newStart = focus - Int(Double(focus - t0) * k)
                spanH = newSpanH
                startOffset = max(0, min(fullSpan - Int(newSpanH * 3600), newStart - first))
            }.onEnded { _ in lastMagnification = 1 }))
        }
    }

    private func tickStep(_ span: Int) -> Int {
        span > 30 * 3600 ? 12 : span > 14 * 3600 ? 6 : span > 7 * 3600 ? 3 : 1
    }

    private func ticks(_ t0: Int, _ t1: Int) -> [Int] {
        let cal = Calendar.current
        let step = tickStep(t1 - t0)
        var d = cal.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(t0)))
        var out: [Int] = []
        while Int(d.timeIntervalSince1970) <= t1 {
            for h in stride(from: 0, to: 24, by: step) {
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
                    Picker("Eenheid", selection: $vm.knots) {
                        Text("km/u").tag(false)
                        Text("knopen").tag(true)
                    }
                    .pickerStyle(.segmented)
                    Stepper("Snelheid door het water: \(PlannerFormat.dec(vm.speedShown)) \(vm.knots ? "kn" : "km/u")",
                            value: $vm.speedShown, in: vm.knots ? 1.5...13.5 : 3...25, step: vm.knots ? 0.1 : 0.5)
                } footer: {
                    Text("Een sleep lelievletten vaart ongeveer 10 km/u (5,4 kn, rompsnelheid). De eenheid geldt ook voor de stroom.")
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
            .navigationTitle("Instellingen stromingplanner")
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

    /// Middernacht als weekdag, anders het uur ("12" of "15:00" bij uurstappen).
    static func tick(_ t: Int, every: Int) -> String {
        let c = Format.clock(t)
        if c == "00:00" { return Format.weekday(t) }
        return every >= 6 ? String(c.prefix(2)) : c
    }

    static func dec(_ v: Double) -> String {
        let s = v == v.rounded() ? String(format: "%.0f", v)
            : abs(v * 10 - (v * 10).rounded()) < 0.001 ? String(format: "%.1f", v) : String(format: "%.2f", v)
        return s.replacingOccurrences(of: ".", with: ",")
    }

    static let kmhPerKnot = 1.852

    /// "2,2 km/u mee" of "1,2 kn tegen", in de eenheid uit de instellingen.
    static func current(_ along: Double?, knots: Bool = UserDefaults.standard.bool(forKey: "vp_knots")) -> String {
        guard let a = along else { return "stroom onbekend" }
        let v = abs(a) * (knots ? 3.6 / kmhPerKnot : 3.6)
        if v < 0.1 { return "geen stroom" }
        return String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
            + (knots ? " kn " : " km/u ") + (a >= 0 ? "mee" : "tegen")
    }

    static func color(_ r: Vaarplanner.Rating) -> Color {
        switch r {
        case .good: return Theme.up
        case .fair: return Theme.warn
        case .poor: return Theme.err
        }
    }
}
