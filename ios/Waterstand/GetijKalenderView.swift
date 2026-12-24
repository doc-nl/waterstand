import SwiftUI

extension AppModel {
    /// Meetpunt waarvan de getijkalender het astronomisch getij haalt: het eigen, of de buur die de
    /// app er al voor gebruikt. nil buiten Nederland of zonder astronomisch getij.
    var kalenderStation: Stations.Station? {
        if let from = shown.astroFrom { return from }
        return Stations.kalenderBron(station)
    }
}

extension Stations {
    /// Waarom er geen getijkalender en getijverschil zijn, voor het in de app gekozen meetpunt.
    static func geenGetij(_ st: Station?) -> String {
        guard let st else { return L("Kies eerst een meetpunt.") }
        if st.land != .nl { return L("De getijkalender en het getijverschil zijn er alleen voor Nederlandse meetpunten.") }
        return L("Geen astronomisch getij voor dit meetpunt.")
    }

    /// Meetpunt met astronomisch getij voor de kalender van `st`: het meetpunt zelf, of (bij een
    /// getijpunt zonder eigen astronomisch getij) het dichtstbijzijnde Nederlandse punt binnen 15 km
    /// met dezelfde hoogtemaat, zoals de app dat ook voor de grafiek doet.
    static func kalenderBron(_ st: Station?) -> Station? {
        guard let st, st.land == .nl else { return nil }
        if st.has(A) { return st }
        guard st.has(T) else { return nil }
        for other in byDistance(st.lat, st.lon) {
            if other === st || !other.has(A) || other.land != .nl || other.has(M) != st.has(M) { continue }
            if distanceKm(st.lat, st.lon, other) > Rws.fallbackKm { break }
            return other
        }
        return nil
    }
}

/// Toestand van de kalender: gekozen maand en dag, opgehaalde maanden en de lijn van de gekozen dag.
@MainActor
final class KalenderModel: ObservableObject {
    enum State {
        case loading, ready(GetijKalender.Month), none, failed
    }

    @Published private(set) var code: String?
    private(set) var msl = false
    @Published private(set) var naam = ""
    /// Tekst als er geen astronomisch getij is (`code` is nil).
    private(set) var geenGetij = ""
    private(set) var lat = 52.0, lon = 4.3
    private(set) var unit = "cm NAP"
    /// Opgeteld bij elke getoonde hoogte: NAP boven ALAT als de hoogte t.o.v. ALAT aan staat, anders 0.
    private(set) var shift = 0
    let today: Int

    @Published var year: Int
    @Published var month: Int
    /// Begin (lokale middernacht) van de gekozen dag.
    @Published var selected: Int
    @Published var showPicker = false
    /// Meetpuntkeuze vanuit de kalender (maand- en dagscherm).
    @Published var showStations = false
    @Published private(set) var states: [String: State] = [:]
    @Published private(set) var curve: [Int]?
    @Published private(set) var curveFor = 0
    @Published private(set) var curveFailed = false

    let cal = Calendar.current

    init(station: Stations.Station?, gekozen: Stations.Station?, now: Int) {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(now)))
        today = Int(start.timeIntervalSince1970)
        selected = today
        let c = cal.dateComponents([.year, .month], from: start)
        year = c.year ?? 2026
        month = c.month ?? 1
        setStation(station, gekozen: gekozen)
    }

    /// Ander meetpunt: gekozen datum blijft staan, de maanden en de daglijn worden opnieuw opgehaald.
    func setStation(_ station: Stations.Station?, gekozen: Stations.Station?) {
        code = station?.code
        msl = station?.has(Stations.M) ?? false
        naam = station?.naam ?? gekozen?.naam ?? L("Meetpunt kiezen")
        geenGetij = Stations.geenGetij(gekozen)
        lat = station?.lat ?? 52.0
        lon = station?.lon ?? 4.3
        let alat = UserDefaults.standard.bool(forKey: "alat") ? Alat.offset(station) : nil
        shift = alat ?? 0
        unit = alat != nil ? "cm ALAT" : msl ? "cm MSL" : "cm NAP"
        states = [:]
        curve = nil
        curveFor = 0
        curveFailed = false
    }

    private func key(_ y: Int, _ m: Int) -> String { "\(y)-\(m)" }

    var state: State { states[key(year, month)] ?? .loading }

    var monthDate: Date { cal.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date() }

    /// Begin van elke dag van de gekozen maand.
    var dayStarts: [Int] {
        let first = monthDate
        let n = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        return (0..<n).map { Int((cal.date(byAdding: .day, value: $0, to: first) ?? first).timeIntervalSince1970) }
    }

    /// Lege vakjes voor de eerste dag (maandag eerst in Nederland, volgens de taal van de telefoon).
    var leadingBlanks: Int {
        (cal.component(.weekday, from: monthDate) - cal.firstWeekday + 7) % 7
    }

    var weekdaySymbols: [String] {
        var c = cal
        c.locale = Taal.huidig.locale
        let s = c.shortStandaloneWeekdaySymbols
        let f = cal.firstWeekday - 1
        return Array(s[f...] + s[..<f])
    }

    func monthOf(_ start: Int) -> (Int, Int) {
        let c = cal.dateComponents([.year, .month], from: Date(timeIntervalSince1970: TimeInterval(start)))
        return (c.year ?? year, c.month ?? month)
    }

    /// De gegevens van een dag, als die maand al binnen is.
    func day(_ start: Int) -> GetijKalender.Day? {
        let (y, m) = monthOf(start)
        guard case .ready(let mo) = states[key(y, m)] ?? .loading else { return nil }
        return mo.days.first { $0.start == start }
    }

    func monthData(_ start: Int) -> GetijKalender.Month? {
        let (y, m) = monthOf(start)
        if case .ready(let mo) = states[key(y, m)] ?? .loading { return mo }
        return nil
    }

    func load(_ y: Int, _ m: Int) async {
        let k = key(y, m)
        if let s = states[k] {
            switch s {
            case .ready, .none: return
            case .loading, .failed: break
            }
        }
        guard let code else {
            states[k] = State.none
            return
        }
        states[k] = .loading
        do {
            if let mo = try await GetijKalender.month(code: code, msl: msl, year: y, month: m, calendar: cal) {
                states[k] = .ready(mo)
            } else {
                states[k] = State.none
            }
        } catch {
            states[k] = .failed
        }
    }

    func loadSelectedMonth() async {
        let (y, m) = monthOf(selected)
        await load(y, m)
    }

    func shiftMonth(_ k: Int) {
        guard let d = cal.date(byAdding: .month, value: k, to: monthDate) else { return }
        let c = cal.dateComponents([.year, .month], from: d)
        year = c.year ?? year
        month = c.month ?? month
        // Zelfde dagnummer in de nieuwe maand (of de laatste dag)
        let dayNo = cal.component(.day, from: Date(timeIntervalSince1970: TimeInterval(selected)))
        let n = cal.range(of: .day, in: .month, for: d)?.count ?? 28
        if let s = cal.date(byAdding: .day, value: min(dayNo, n) - 1, to: monthDate) {
            selected = Int(s.timeIntervalSince1970)
        }
    }

    func shiftDay(_ k: Int) {
        let cur = Date(timeIntervalSince1970: TimeInterval(selected))
        guard let d = cal.date(byAdding: .day, value: k, to: cur) else { return }
        select(d)
    }

    func select(_ date: Date) {
        let s = cal.startOfDay(for: date)
        selected = Int(s.timeIntervalSince1970)
        let c = cal.dateComponents([.year, .month], from: s)
        year = c.year ?? year
        month = c.month ?? month
    }

    func loadCurve() async {
        let start = selected
        guard let code else { return }
        if curveFor == start && curve != nil { return }
        curve = nil
        curveFailed = false
        curveFor = start
        let end = Int((cal.date(byAdding: .day, value: 1, to: Date(timeIntervalSince1970: TimeInterval(start)))
                       ?? Date(timeIntervalSince1970: TimeInterval(start + 86400))).timeIntervalSince1970)
        do {
            let c = try await GetijKalender.curve(code: code, from: start, to: end)
            if curveFor == start { curve = c }
        } catch {
            if curveFor == start { curveFailed = true }
        }
    }

    /// "springtij", "doodtij", "morgen springtij" of "over 5 dagen doodtij" (binnen de geladen maanden).
    func tag(_ d: GetijKalender.Day) -> (text: String, color: Color)? {
        if d.spring { return (L("springtij"), Theme.warn) }
        if d.neap { return (L("doodtij"), Theme.down) }
        var days: [GetijKalender.Day] = []
        let (y, m) = monthOf(d.start)
        for k in 0...1 {
            guard let dt = cal.date(byAdding: .month, value: k, to: cal.date(from: DateComponents(year: y, month: m, day: 1)) ?? Date()) else { continue }
            let c = cal.dateComponents([.year, .month], from: dt)
            if case .ready(let mo) = states[key(c.year ?? 0, c.month ?? 0)] ?? .loading { days += mo.days }
        }
        guard let next = days.first(where: { $0.start > d.start && ($0.spring || $0.neap) }) else { return nil }
        let n = Int((Double(next.start - d.start) / 86400).rounded())
        let springNext = next.spring
        if n == 1 {
            return (springNext ? L("morgen springtij") : L("morgen doodtij"), Theme.stn)
        }
        return (springNext ? L("over {0} dagen springtij", n) : L("over {0} dagen doodtij", n), Theme.stn)
    }

    // MARK: - Opmaak

    /// Hoog- en laagwater als rijen van twee: alle laagwaters links, alle hoogwaters rechts, elke
    /// kolom op volgorde van tijd en allebei bovenaan beginnend (geen trapje met lege vakken).
    static func lwHwCells(_ extremes: [GetijKalender.Extreme]) -> [GetijKalender.Extreme?] {
        let lows = extremes.filter { !$0.high }, highs = extremes.filter { $0.high }
        return (0..<max(lows.count, highs.count)).flatMap { i -> [GetijKalender.Extreme?] in
            [i < lows.count ? lows[i] : nil, i < highs.count ? highs[i] : nil]
        }
    }

    static func format(_ template: String, _ t: Int) -> String {
        let f = DateFormatter()
        f.locale = Taal.huidig.locale
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(t)))
    }

    var monthTitle: String { Self.format("LLLLyyyy", Int(monthDate.timeIntervalSince1970)) }
}

// MARK: - Maandoverzicht

/// Getijkalender: per maand het getijverschil per dag, springtij en doodtij, maanfasen, en per dag de
/// hoog- en laagwatertijden. Tik op de maandnaam om een datum te kiezen.
struct GetijKalenderView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var k: KalenderModel
    @Environment(\.dismiss) private var dismiss
    @State private var showDay = false

    init(station: Stations.Station?, gekozen: Stations.Station?, now: Int) {
        _k = StateObject(wrappedValue: KalenderModel(station: station, gekozen: gekozen, now: now))
    }

    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        NavigationStack {
            Group {
                if verticalSizeClass == .compact {
                    // Liggend: maand links, dagkaart rechts, zodat je ze tegelijk ziet
                    HStack(alignment: .top, spacing: 16) {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                header
                                monthNav.padding(.top, 14)
                                grid.padding(.top, 10)
                                status
                                legend.padding(.top, 10)
                            }
                            .padding(.leading, 16)
                            .padding(.top, 8)
                            .padding(.bottom, 20)
                        }
                        ScrollView {
                            card.padding(.top, 8).padding(.trailing, 16).padding(.bottom, 20)
                        }
                        .frame(width: 320)
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            header
                            monthNav.padding(.top, 14)
                            grid.padding(.top, 10)
                            status
                            legend.padding(.top, 10)
                            card.padding(.top, 14)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 20)
                    }
                }
            }
            .dekStatusbalk()
            .background(Theme.bg.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showDay) { KalenderDagView(k: k) }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $k.showPicker) { DatumKiezer(k: k) }
        .sheet(isPresented: $k.showStations) {
            NavigationStack { StationPickerView() }
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .nightFilter(model.nightActive)
        }
        // Ander meetpunt gekozen (ook "automatisch", dat pas later een plek vindt): kalender volgt
        .onChange(of: model.station?.code) {
            k.setStation(model.kalenderStation, gekozen: model.station)
        }
        .task(id: "\(k.code ?? "-")-\(k.year)-\(k.month)") {
            await k.load(k.year, k.month)
            // De volgende maand alvast, voor "over 3 dagen springtij" aan het eind van de maand
            if let d = k.cal.date(byAdding: .month, value: 1, to: k.monthDate) {
                let c = k.cal.dateComponents([.year, .month], from: d)
                await k.load(c.year ?? 0, c.month ?? 0)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(L("Getijkalender"))
                    .font(.hoofd(26, weight: .bold))
                    .foregroundColor(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Sluitknop { dismiss() }
            }
            KalenderMeetpuntKnop(k: k, size: 21, weight: .semibold)
        }
    }

    private var monthNav: some View {
        HStack {
            navButton("chevron.left", L("Vorige maand")) { k.shiftMonth(-1) }
            Spacer()
            Button { k.showPicker = true } label: {
                HStack(spacing: 8) {
                    Text(k.monthTitle)
                        .font(.hoofd(19, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Image(systemName: "chevron.down")
                        .font(.hoofd(13, weight: .bold))
                        .foregroundColor(Theme.gear)
                }
                .frame(minHeight: 44)
                .padding(.horizontal, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("Kies een datum"))
            .accessibilityInputLabels([k.monthTitle, L("Kies een datum")])
            Spacer()
            navButton("chevron.right", L("Volgende maand")) { k.shiftMonth(1) }
        }
    }

    private var grid: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        let mo: GetijKalender.Month? = { if case .ready(let m) = k.state { return m } else { return nil } }()
        let ranges = mo?.days.compactMap(\.range) ?? []
        let lo = ranges.min() ?? 0, hi = ranges.max() ?? 1
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(Array(k.weekdaySymbols.enumerated()), id: \.offset) { _, s in
                    Text(s).font(.hoofd(12)).foregroundColor(Theme.dim).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: cols, spacing: 6) {
                // Negatieve id's voor de lege vakjes, zodat ze niet botsen met de dagen
                ForEach(Array(-k.leadingBlanks..<0), id: \.self) { _ in
                    Color.clear.frame(height: 64)
                }
                ForEach(Array(k.dayStarts.enumerated()), id: \.element) { i, start in
                    dayCell(number: i + 1, start: start, day: mo?.days.first(where: { $0.start == start }),
                            tidal: mo?.tidal ?? false, lo: lo, hi: hi)
                }
            }
        }
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
            let w = v.translation.width
            if abs(w) > 60 && abs(w) > abs(v.translation.height) * 1.5 { k.shiftMonth(w < 0 ? 1 : -1) }
        })
    }

    private func dayNumber(_ number: Int, _ isToday: Bool) -> some View {
        Text(String(number))
            .font(.hoofd(14, weight: isToday ? .heavy : .semibold))
            .foregroundColor(isToday ? Theme.meas : Theme.text)
            .lineLimit(1)
            .fixedSize()
    }

    /// S of D en het maantje, allebei als een dag springtij (of doodtij) en een maanfase heeft.
    private func dayMark(_ day: GetijKalender.Day?) -> some View {
        HStack(spacing: 2) {
            if day?.spring == true {
                Text(L("S")).font(.hoofd(11, weight: .heavy)).foregroundColor(Theme.warn).fixedSize()
            } else if day?.neap == true {
                Text(L("D")).font(.hoofd(11, weight: .heavy)).foregroundColor(Theme.down).fixedSize()
            }
            if let q = day?.quarter {
                MoonView(phase: q).frame(width: 11, height: 11).accessibilityHidden(true)
            }
        }
    }

    private func dayCell(number: Int, start: Int, day: GetijKalender.Day?, tidal: Bool, lo: Int, hi: Int) -> some View {
        let on = start == k.selected
        let isToday = start == k.today
        let barColor: Color = day?.spring == true ? Theme.warn : day?.neap == true ? Theme.down : on ? Theme.meas : Theme.astro
        var barHeight: CGFloat = 0
        if tidal, let r = day?.range {
            barHeight = hi > lo ? 6 + CGFloat(r - lo) / CGFloat(hi - lo) * 28 : 20
        }
        var label = "\(number) \(KalenderModel.format("MMMM", start))"
        if let r = day?.range { label += ", " + L("getijverschil {0} cm", r) }
        if day?.spring == true { label += ", " + L("springtij") }
        if day?.neap == true { label += ", " + L("doodtij") }
        return Button {
            // Een veeg naar een andere maand die op een dag begint, kan daarna nog als tik op die
            // dag aankomen: dan niet de dag uit de vorige maand kiezen
            if k.monthOf(start) == (k.year, k.month) { k.selected = start }
        } label: {
            VStack(spacing: 0) {
                // Past het dagnummer niet naast maantje/S/D (smal scherm, grotere tekst), dan het
                // teken eronder in plaats van "…" als dagnummer
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 2) {
                        dayNumber(number, isToday)
                        Spacer(minLength: 0)
                        dayMark(day)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        dayNumber(number, isToday)
                        dayMark(day)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 3)
                    .fill(barColor)
                    .frame(width: 8, height: barHeight)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(RoundedRectangle(cornerRadius: 10).fill(on ? Theme.btn : Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Theme.meas : Color.clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private var status: some View {
        switch k.state {
        case .loading:
            if k.code != nil {
                Text(L("astronomisch getij ophalen…"))
                    .font(.hoofd(14)).foregroundColor(Theme.dim).padding(.top, 10)
            } else {
                Text(k.geenGetij)
                    .font(.hoofd(14)).foregroundColor(Theme.dim).padding(.top, 10)
            }
        case .none:
            Text(k.code == nil ? k.geenGetij
                 : L("Rijkswaterstaat heeft voor deze maand (nog) geen astronomisch getij."))
                .font(.hoofd(14)).foregroundColor(Theme.dim).padding(.top, 10)
        case .failed:
            Button {
                Task { await k.load(k.year, k.month) }
            } label: {
                Text(L("Ophalen bij Rijkswaterstaat lukte niet. Tik om opnieuw te proberen."))
                    .font(.hoofd(14)).foregroundColor(Theme.err)
                    .frame(minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        case .ready(let mo):
            if !mo.tidal {
                Text(L("Hier is nauwelijks getij (gemiddeld {0} cm).", mo.mean))
                    .font(.hoofd(14)).foregroundColor(Theme.dim).padding(.top, 10)
            }
        }
    }

    @ViewBuilder
    private var legend: some View {
        if case .ready(let mo) = k.state, mo.tidal {
            let bar = Text(L("staafje = getijverschil"))
            let spring = Text(L("S")).bold().foregroundColor(Theme.warn) + Text(" " + L("springtij"))
            let neap = Text(L("D")).bold().foregroundColor(Theme.down) + Text(" " + L("doodtij"))
            // Eén regel als het past, anders twee (smal scherm, grotere tekst). Het gemiddelde
            // getijverschil staat al in de dagkaart eronder.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { bar; spring; neap }
                    .lineLimit(1).fixedSize()
                VStack(alignment: .leading, spacing: 3) {
                    bar.lineLimit(1).fixedSize()
                    HStack(spacing: 14) { spring; neap }.lineLimit(1).fixedSize()
                }
                VStack(alignment: .leading, spacing: 3) {
                    bar
                    HStack(spacing: 14) { spring; neap }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
            .font(.hoofd(12))
            .foregroundColor(Theme.stn)
        }
    }

    /// Laagwater altijd links, hoogwater rechts (anders verspringen ze per dag), in een raster zodat
    /// LW, HW, tijden en hoogtes onder elkaar staan. Past dat niet (smal scherm, grotere tekst), dan
    /// eerst zonder "cm" en anders één kolom op volgorde van tijd.
    private func lwHw(_ extremes: [GetijKalender.Extreme]) -> some View {
        let cells = KalenderModel.lwHwCells(extremes)
        let rows = stride(from: 0, to: cells.count, by: 2).map { (cells[$0], cells[$0 + 1]) }
        return ViewThatFits(in: .horizontal) {
            lwHwGrid(rows, unit: true)
            lwHwGrid(rows, unit: false)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 6) {
                ForEach(extremes, id: \.t) { e in
                    GridRow { lwHwParts(e, unit: true) }
                        .accessibilityElement(children: .combine)
                }
            }
        }
        .font(.hoofd(16))
        .lineLimit(1)
    }

    private func lwHwGrid(_ rows: [(GetijKalender.Extreme?, GetijKalender.Extreme?)], unit: Bool) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    lwHwSlot(row.0, unit: unit)
                    Color.clear.frame(width: 6, height: 1).gridCellUnsizedAxes(.vertical)
                    lwHwSlot(row.1, unit: unit)
                }
            }
        }
        .fixedSize()
    }

    /// Drie cellen (soort, tijd, hoogte), of drie lege als er aan deze kant niets is.
    @ViewBuilder
    private func lwHwSlot(_ e: GetijKalender.Extreme?, unit: Bool) -> some View {
        if let e {
            lwHwParts(e, unit: unit)
        } else {
            ForEach(0..<3, id: \.self) { _ in
                Color.clear.frame(width: 1, height: 1).gridCellUnsizedAxes([.horizontal, .vertical])
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private func lwHwParts(_ e: GetijKalender.Extreme, unit: Bool) -> some View {
        Text(e.high ? L("HW") : L("LW"))
            .font(.hoofd(12, weight: .bold))
            .foregroundColor(e.high ? Theme.meas : Theme.leg)
            .accessibilityLabel(e.high ? L("hoogwater") : L("laagwater"))
        Text(Format.clock(e.t)).monospacedDigit().foregroundColor(Theme.text)
        Text(Format.signed(e.cm + k.shift) + (unit ? " cm" : "")).monospacedDigit().foregroundColor(Theme.stn)
            .gridColumnAlignment(.trailing)
    }

    @ViewBuilder
    private var card: some View {
        if let d = k.day(k.selected) {
            VStack(alignment: .leading, spacing: 0) {
                let title = Text(KalenderModel.format("EEEEdMMMM", d.start))
                    .font(.hoofd(17, weight: .bold))
                    .foregroundColor(Theme.text)
                let tag = k.tag(d).map { Text($0.text).font(.hoofd(13, weight: .semibold)).foregroundColor($0.color) }
                // Datum en "over 4 dagen springtij" naast elkaar als het past, anders onder elkaar
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        title.lineLimit(1).fixedSize()
                        Spacer()
                        tag?.lineLimit(1).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        title.lineLimit(1).minimumScaleFactor(0.7)
                        tag
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let r = d.range, let mo = k.monthData(d.start), mo.tidal {
                    Text(L("getijverschil {0} cm (maandgemiddelde {1} cm)", r, mo.mean))
                        .font(.hoofd(13))
                        .foregroundColor(Theme.stn)
                        .padding(.top, 2)
                }
                lwHw(d.extremes)
                    .padding(.top, 10)
                if !d.extremes.isEmpty {
                    Text(L("Astronomisch getij, zonder wind en afvoer")
                         + " (" + k.unit.replacingOccurrences(of: " ", with: "\u{00A0}") + ")")
                        .font(.hoofd(12))
                        .foregroundColor(Theme.stn)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                }
                HStack {
                    Spacer()
                    Button { showDay = true } label: {
                        HStack(spacing: 6) {
                            Text(L("Dag bekijken"))
                            Image(systemName: "chevron.right").font(.hoofd(13, weight: .bold))
                        }
                        .font(.hoofd(15, weight: .semibold))
                        .foregroundColor(Theme.meas)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panel))
        }
    }
}

/// Knop met een pijltje, voor vorige/volgende maand of dag.
@MainActor
private func navButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: icon)
            .font(.hoofd(16, weight: .bold))
            .foregroundColor(Theme.text)
            .frame(width: 44, height: 44)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.btn))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
}

// MARK: - Datum kiezen

struct DatumKiezer: View {
    @ObservedObject var k: KalenderModel
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date

    init(k: KalenderModel) {
        self.k = k
        _date = State(initialValue: Date(timeIntervalSince1970: TimeInterval(k.selected)))
    }

    var body: some View {
        NavigationStack {
            VStack {
                DatePicker(L("Datum"), selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(Theme.meas)
                    .padding(.horizontal)
                Button(L("Vandaag")) {
                    k.select(Date(timeIntervalSince1970: TimeInterval(k.today)))
                    dismiss()
                }
                    .frame(minHeight: 44)
                Spacer()
            }
            .navigationTitle(L("Kies een datum"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SluitToolbarItem { dismiss() }
            }
            .background(Theme.bg.ignoresSafeArea())
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        // Een dag aantikken (of Vandaag) kiest hem meteen; het kruisje sluit zonder te kiezen.
        .onChange(of: date) { _, nieuw in
            k.select(nieuw)
            dismiss()
        }
    }
}

// MARK: - Dag

/// Eén dag: getijlijn, hoog- en laagwater, getijverschil, zon en maan. Pijltjes of vegen voor de
/// vorige of volgende dag.
struct KalenderDagView: View {
    @ObservedObject var k: KalenderModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let d = k.day(k.selected)
        let mid = k.selected + 12 * 3600
        let sun = Astro.sun(mid, k.lat, k.lon)
        let moon = Astro.moon(mid, k.lat, k.lon)
        let phase = WaterData.moonPhase(mid)
        return ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Button { dismiss() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left").font(.hoofd(16, weight: .bold))
                            Text(L("Kalender")).font(.hoofd(16))
                        }
                        .foregroundColor(Theme.meas)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button { k.showPicker = true } label: {
                        Image(systemName: "calendar")
                            .font(.hoofd(18, weight: .semibold))
                            .foregroundColor(Theme.gear)
                            .frame(width: 44, height: 44)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.btn))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Kies een datum"))
                }

                HStack(spacing: 8) {
                    navButton("chevron.left", L("Vorige dag")) { k.shiftDay(-1) }
                    VStack(spacing: 2) {
                        Text(KalenderModel.format("EEEEdMMMMyyyy", k.selected))
                            .font(.hoofd(18, weight: .bold))
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        KalenderMeetpuntKnop(k: k, size: 13)
                    }
                    .frame(maxWidth: .infinity)
                    navButton("chevron.right", L("Volgende dag")) { k.shiftDay(1) }
                }

                if let d {
                    pills(d)
                    chart(d, sun: sun)
                    extremes(d)
                } else {
                    missing
                }
                sunMoon(sun: sun, moon: moon, phase: phase)

                Text(L("Astronomisch getij van Rijkswaterstaat: alleen de invloed van zon en maan. Wind en rivierafvoer kunnen de echte waterstand tientallen centimeters hoger of lager maken."))
                    .font(.hoofd(12))
                    .foregroundColor(Theme.stn)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .dekStatusbalk()
        .background(Theme.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
            let w = v.translation.width
            if abs(w) > 60 && abs(w) > abs(v.translation.height) * 1.5 { k.shiftDay(w < 0 ? 1 : -1) }
        })
        .task(id: "\(k.code ?? "-")-\(k.selected)") {
            await k.loadSelectedMonth()
            await k.loadCurve()
        }
    }

    @ViewBuilder
    private var missing: some View {
        let (y, m) = k.monthOf(k.selected)
        let st = k.states["\(y)-\(m)"]
        Group {
            if k.code == nil {
                Text(k.geenGetij)
            } else if case .some(.none) = st {
                Text(L("Rijkswaterstaat heeft voor deze datum (nog) geen astronomisch getij."))
            } else if case .some(.failed) = st {
                Text(L("Ophalen bij Rijkswaterstaat lukte niet.")).foregroundColor(Theme.err)
            } else {
                Text(L("astronomisch getij ophalen…"))
            }
        }
        .font(.hoofd(14))
        .foregroundColor(Theme.dim)
        .frame(maxWidth: .infinity, minHeight: 120)
    }

    private func pills(_ d: GetijKalender.Day) -> some View {
        // Naast elkaar als het past, anders onder elkaar (smal scherm, grotere tekst)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { pillTexts(d) }
            VStack(spacing: 6) { pillTexts(d) }
        }
    }

    @ViewBuilder
    private func pillTexts(_ d: GetijKalender.Day) -> some View {
        if let t = k.tag(d) {
            Text(t.text)
                .font(.hoofd(13, weight: .semibold))
                .foregroundColor(t.color)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
        }
        if let r = d.range, let mo = k.monthData(d.start), mo.tidal {
            Text(L("getijverschil {0} cm", r) + " " + Format.dot + " " + L("gemiddeld {0} cm", mo.mean))
                .font(.hoofd(13))
                .foregroundColor(Theme.leg)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
        }
    }

    private func chart(_ d: GetijKalender.Day, sun: Astro.RiseSet) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            KalenderDagChart(day: d, curve: k.curveFor == d.start ? k.curve : nil, shift: k.shift, sun: sun, now: AppModel.nowS())
                .frame(height: 190)
            HStack(spacing: 14) {
                Text(k.unit + ", " + L("astronomisch"))
                Text(L("donker = nacht"))
                if k.curveFailed { Text(L("lijn niet opgehaald")).foregroundColor(Theme.err) }
            }
            .font(.hoofd(12))
            .foregroundColor(Theme.stn)
            .padding(.horizontal, 4)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panel))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(d.extremes.map { "\($0.high ? L("hoogwater") : L("laagwater")) \(Format.clock($0.t)), \($0.cm + k.shift) \(k.unit)" }.joined(separator: "; "))
    }

    private func extremes(_ d: GetijKalender.Day) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(d.extremes.enumerated()), id: \.element.t) { i, e in
                HStack {
                    Text(e.high ? L("hoogwater") : L("laagwater"))
                        .font(.hoofd(13, weight: .bold))
                        .foregroundColor(e.high ? Theme.meas : Theme.leg)
                        .frame(width: 92, alignment: .leading)
                    Text(Format.clock(e.t)).monospacedDigit().foregroundColor(Theme.text)
                    Spacer()
                    Text(Format.signed(e.cm + k.shift) + " " + k.unit).monospacedDigit().foregroundColor(Theme.stn)
                }
                .font(.hoofd(17))
                .frame(height: 38)
                .accessibilityElement(children: .combine)
                if i < d.extremes.count - 1 { Theme.grid.frame(height: 1) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panel))
    }

    private func sunMoon(sun: Astro.RiseSet, moon: Astro.RiseSet, phase: Double) -> some View {
        let dash = "\u{2013}"
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "sun.max.fill").foregroundColor(Theme.warn).frame(width: 20)
                (Text(L("zon op") + " ").foregroundColor(Theme.stn)
                    + Text(sun.rise != 0 ? Format.clock(sun.rise) : dash).bold()
                    + Text(" " + Format.dot + " " + L("onder") + " ").foregroundColor(Theme.stn)
                    + Text(sun.set != 0 ? Format.clock(sun.set) : dash).bold())
            }
            HStack(spacing: 10) {
                MoonView(phase: phase).frame(width: 18, height: 18).frame(width: 20)
                (Text(L("maan op") + " ").foregroundColor(Theme.stn)
                    + Text(moon.rise != 0 ? Format.clock(moon.rise) : dash).bold()
                    + Text(" " + Format.dot + " " + L("onder") + " ").foregroundColor(Theme.stn)
                    + Text(moon.set != 0 ? Format.clock(moon.set) : dash).bold()
                    + Text(" " + Format.dot + " " + L("{0}% verlicht", Int((WaterData.moonIllumination(phase) * 100).rounded()))).foregroundColor(Theme.stn))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .font(.hoofd(15))
        .foregroundColor(Theme.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panel))
    }
}

/// Getijlijn van één dag (astronomisch, gestippeld zoals in de grafiek), met de nacht donkerder en
/// hoog- en laagwater met hun tijd.
struct KalenderDagChart: View {
    let day: GetijKalender.Day
    let curve: [Int]?
    let shift: Int
    let sun: Astro.RiseSet
    let now: Int

    var body: some View {
        Canvas { ctx, size in
            var vals = day.extremes.map(\.cm)
            if let c = curve { vals += c.filter { $0 != WaterData.noValue } }
            vals = vals.map { $0 + shift }
            guard let vmin = vals.min(), let vmax = vals.max() else { return }
            let pad = max(5, Double(vmax - vmin) * 0.12)
            let lo = Double(vmin) - pad, hi = Double(vmax) + pad
            let range = hi - lo
            let step = [5.0, 10, 20, 25, 50, 100, 200, 250, 500].first { range / $0 <= 4 } ?? 1000
            // Linkermarge zo breed als het breedste aslabel ("+100", "−1130"), anders valt het eraf
            var labelWidth: CGFloat = 0
            var lv = (lo / step).rounded(.up) * step
            while lv <= hi {
                let t = ctx.resolve(Text(Format.signed(Int(lv))).font(.hoofd(11)))
                labelWidth = max(labelWidth, t.measure(in: size).width)
                lv += step
            }
            let left: CGFloat = max(34, ceil(labelWidth) + 10), right: CGFloat = 6, top: CGFloat = 18, bottom: CGFloat = 22
            let w = size.width - left - right, h = size.height - top - bottom
            let span = CGFloat(max(1, day.end - day.start))
            func x(_ t: Int) -> CGFloat { left + CGFloat(t - day.start) / span * w }
            func y(_ v: Double) -> CGFloat { top + h - CGFloat((v - lo) / (hi - lo)) * h }

            // Nacht
            let night = Theme.bg.opacity(0.8)
            if sun.rise != 0 { ctx.fill(Path(CGRect(x: left, y: top, width: x(sun.rise) - left, height: h)), with: .color(night)) }
            if sun.set != 0 { ctx.fill(Path(CGRect(x: x(sun.set), y: top, width: left + w - x(sun.set), height: h)), with: .color(night)) }

            // Hulplijnen op ronde waarden
            var v = (lo / step).rounded(.up) * step
            while v <= hi {
                let yy = y(v)
                var p = Path()
                p.move(to: CGPoint(x: left, y: yy))
                p.addLine(to: CGPoint(x: left + w, y: yy))
                ctx.stroke(p, with: .color(v == 0 ? Theme.zero : Theme.grid), lineWidth: 1)
                ctx.draw(Text(Format.signed(Int(v))).font(.hoofd(11)).foregroundColor(Theme.stn),
                         at: CGPoint(x: left - 6, y: yy), anchor: .trailing)
                v += step
            }
            for hr in stride(from: 0, through: 24, by: 6) {
                // Op de klok, niet op een vaste afstand: bij het verzetten van de klok duurt een dag 23 of 25 uur
                let t = hr == 24 ? day.end : Calendar.current.date(bySettingHour: hr, minute: 0, second: 0,
                                                                   of: Date(timeIntervalSince1970: TimeInterval(day.start)))
                    .map { Int($0.timeIntervalSince1970) } ?? day.start + hr * 3600
                ctx.draw(Text(String(format: "%02d", hr)).font(.hoofd(11)).foregroundColor(Theme.stn),
                         at: CGPoint(x: x(t), y: top + h + 12), anchor: .center)
            }

            // Lijn
            if let c = curve {
                var p = Path()
                var pen = false
                for (i, val) in c.enumerated() {
                    guard val != WaterData.noValue else { pen = false; continue }
                    let pt = CGPoint(x: x(day.start + i * GetijKalender.slot), y: y(Double(val + shift)))
                    if pen { p.addLine(to: pt) } else { p.move(to: pt); pen = true }
                }
                ctx.stroke(p, with: .color(Theme.astro), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [5, 5]))
            }

            // Nu
            if now >= day.start && now < day.end {
                var p = Path()
                p.move(to: CGPoint(x: x(now), y: top))
                p.addLine(to: CGPoint(x: x(now), y: top + h))
                ctx.stroke(p, with: .color(Theme.text.opacity(0.5)), lineWidth: 1)
            }

            // Hoog- en laagwater
            for e in day.extremes {
                let c = e.high ? Theme.meas : Theme.leg
                let pt = CGPoint(x: x(e.t), y: y(Double(e.cm + shift)))
                ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 4, y: pt.y - 4, width: 8, height: 8)), with: .color(c))
                let ly = e.high ? max(top - 6, pt.y - 11) : min(top + h + 4, pt.y + 12)
                let lx = min(max(pt.x, left + 16), left + w - 16)
                ctx.draw(Text(Format.clock(e.t)).font(.hoofd(11, weight: .bold)).foregroundColor(c),
                         at: CGPoint(x: lx, y: ly), anchor: .center)
            }
        }
    }
}

private extension View {
    /// Achtergrond achter de statusbalk, zodat verschoven inhoud niet door de klok heen loopt.
    func dekStatusbalk() -> some View {
        overlay(alignment: .top) {
            GeometryReader { geo in
                Theme.bg
                    .frame(height: geo.safeAreaInsets.top)
                    .offset(y: -geo.safeAreaInsets.top)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Naam van het meetpunt met pijltje: tik om een ander meetpunt te kiezen, zonder de kalender te
/// sluiten. De gekozen datum blijft staan.
struct KalenderMeetpuntKnop: View {
    @ObservedObject var k: KalenderModel
    let size: CGFloat
    var weight: Font.Weight = .regular

    var body: some View {
        Button { k.showStations = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.hoofd(size - 1, weight: .semibold))
                    .foregroundColor(Theme.meas)
                Text(k.naam)
                    .font(.hoofd(size, weight: weight))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: "chevron.down")
                    .font(.hoofd(size - 3, weight: .bold))
                    .foregroundColor(Theme.gear)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("Meetpunt: {0}", k.naam))
        .accessibilityInputLabels([k.naam, L("Meetpunt kiezen")])
        .accessibilityHint(L("Kies een ander meetpunt"))
    }
}
