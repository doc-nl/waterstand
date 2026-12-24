import SwiftUI

/// Zon en maan: op- en ondergang, schemering, maanfase, getijklok (springtij/doodtij) en het
/// getijverschil bij het meetpunt een maand vooruit. Kruisje rechtsboven (of tik ergens) om terug te gaan.
struct MoonScreen: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var getij: GetijMaand.Info?
    @State private var getijState = GetijState.loading
    @State private var showKalender = false

    enum GetijState { case loading, ready, none, failed }

    /// Meetpunt waarvan het getijverschil komt: hetzelfde als voor de getijkalender, zodat beide
    /// dezelfde springtij- en doodtijdag noemen.
    private var bron: Stations.Station? { model.kalenderStation }
    private var astroCode: String? { bron?.code }

    var body: some View {
        let now = model.now
        let phase = WaterData.moonPhase(now)
        let lat = model.hasHome ? model.homeLat : model.station?.lat ?? 52.0
        let lon = model.hasHome ? model.homeLon : model.station?.lon ?? 4.3
        let sn = WaterData.springNeap(now)
        let perDay = 1.0 / WaterData.synodic
        let toSpring = min(daysUntil(phase, perDay), daysUntil(phase, 0.5 + perDay))
        let toNeap = min(daysUntil(phase, 0.25 + perDay), daysUntil(phase, 0.75 + perDay))
        // Kop en "over n dagen": met het getij van het meetpunt alleen daaruit (dezelfde dagen als de
        // getijkalender en de regels onderaan), zodat ze elkaar niet tegenspreken. Zonder getij van het
        // meetpunt (België, Duitsland, rivier) volgens de maan. Tijdens het ophalen nog niets, anders
        // sprong "over 7 dagen" naar "over 10 dagen".
        var kop = sn
        var days = Int((sn > 0 ? toNeap : sn < 0 ? toSpring : min(toSpring, toNeap)).rounded())
        var toSpringNext = sn > 0 ? false : sn < 0 ? true : toSpring < toNeap
        var showDays = true
        let waiting = getijState == .loading && astroCode != nil
        if let g = getij, g.tidal {
            // Eerstvolgende springtij- of doodtijdag na vandaag
            var next: (day: Int, spring: Bool)?
            for (index, spring) in [(g.spring, true), (g.neap, false)] {
                guard let i = index, i > g.today else { continue }
                if next == nil || i < next!.day { next = (i, spring) }
            }
            if g.spring == g.today { kop = 1 } else if g.neap == g.today { kop = -1 } else { kop = 0 }
            if let next {
                days = next.day - g.today
                toSpringNext = next.spring
            } else {
                showDays = false
            }
        } else if waiting {
            kop = 0
            showDays = false
        }
        let what = toSpringNext ? L("springtij") : L("doodtij")
        let kopText = kop > 0 ? L("Springtij") : kop < 0 ? L("Doodtij")
            : waiting ? " " : (toSpringNext ? L("Naar springtij") : L("Naar doodtij"))

        return ScrollView {
            VStack(spacing: 0) {
                Text(L("Zon en maan"))
                    .font(.hoofd(24, weight: .bold))
                    .foregroundColor(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 16)
                riseSet(L("Zon"), Astro.sun(now, lat, lon))
                riseSet(L("Maan"), Astro.moon(now, lat, lon))
                twilight(L("Burgerlijke schemering"), Astro.twilight(now, lat, lon, depth: 6))
                    .padding(.top, 10)
                twilight(L("Nautische schemering"), Astro.twilight(now, lat, lon, depth: 12))
                Text(L("van eerste licht tot donker: zon 6° of 12° onder de horizon"))
                    .font(.hoofd(13))
                    .foregroundColor(Theme.dim)
                    .padding(.top, 2)

                HStack(alignment: .top) {
                    VStack(spacing: 0) {
                        MoonView(phase: phase).frame(width: 110, height: 110)
                        Text(Astro.phaseName(phase))
                            .font(.hoofd(17, weight: .medium))
                            .foregroundColor(Theme.text)
                            .padding(.top, 12)
                            .padding(.bottom, 2)
                        Text(L("{0}% verlicht", Int((WaterData.moonIllumination(phase) * 100).rounded())))
                            .font(.hoofd(14))
                            .foregroundColor(Theme.dim)
                    }
                    .frame(maxWidth: .infinity)
                    VStack(spacing: 0) {
                        Text(L("nieuw")).font(.hoofd(13)).foregroundColor(Theme.dim)
                        TideClockView(phase: phase).frame(width: 140, height: 140)
                        Text(L("vol")).font(.hoofd(13)).foregroundColor(Theme.dim)
                        Text(kopText)
                            .font(.hoofd(17, weight: .medium))
                            .foregroundColor(kop > 0 ? Theme.meas : kop < 0 ? Theme.leg : Theme.text)
                            .padding(.top, 10)
                            .padding(.bottom, 2)
                        Text(!showDays ? " " : days <= 1 ? L("{0} over 1 dag", what) : L("{0} over {1} dagen", what, days))
                            .font(.hoofd(14))
                            .foregroundColor(Theme.dim)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.top, 28)
                .padding(.bottom, 8)

                // Als blok gecentreerd, de streepjes onder elkaar
                VStack(alignment: .leading, spacing: 6) {
                    key(Theme.meas, .vol, L("springtij (meestal 1 tot 4 dagen na nieuwe en volle maan)"))
                    key(Theme.astro, .stippels, L("doodtij (meestal 1 tot 4 dagen na een kwartier)"))
                }
                .padding(.top, 20)

                tideSection.padding(.top, 32)

                Button { showKalender = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "calendar")
                        Text(L("Getijkalender"))
                    }
                    .font(.hoofd(17, weight: .semibold))
                    .foregroundColor(Theme.meas)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 16)
                    .background(Capsule().fill(Theme.btn))
                }
                .buttonStyle(.plain)
                .padding(.top, 20)
            }
            .padding(.horizontal, 16)
            .padding(.top, 32)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        // De statusbalk krijgt een eigen achtergrond: anders schuift de inhoud bij scrollen door de klok en
        // de statusicoontjes heen
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear.frame(height: 0).background(Theme.bg.ignoresSafeArea(edges: .top))
        }
        .background(Theme.bg.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { dismiss() }   // tik ergens blijft ook werken
        .overlay(alignment: .topTrailing) { closeButton }
        .preferredColorScheme(.dark)
        .task(id: astroCode) { await loadGetij() }
        .fullScreenCover(isPresented: $showKalender) {
            GetijKalenderView(station: model.kalenderStation, gekozen: model.station, now: model.now)
                .environmentObject(model)
                .nightFilter(model.nightActive)
        }
    }

    /// Kruisje rechtsboven, blijft staan als je scrolt.
    private var closeButton: some View {
        Sluitknop { dismiss() }
            .padding(.trailing, 8)
    }

    private func loadGetij() async {
        guard let code = astroCode else {
            getijState = .none
            return
        }
        getijState = .loading
        do {
            getij = try await GetijMaand.load(code: code, msl: bron?.has(Stations.M) ?? false, now: model.now)
            getijState = getij == nil ? .none : .ready
        } catch {
            getijState = .failed
        }
    }

    // MARK: - Getijverschil

    @ViewBuilder
    private var tideSection: some View {
        VStack(spacing: 0) {
            Text(L("Getijverschil"))
                .font(.hoofd(20, weight: .bold))
                .foregroundColor(Theme.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            Text(bron?.naam ?? model.station?.naam ?? "")
                .font(.hoofd(14))
                .foregroundColor(Theme.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.bottom, 12)
            switch getijState {
            case .loading:
                Text(L("astronomisch getij ophalen…")).font(.hoofd(14)).foregroundColor(Theme.dim)
            case .none:
                Text(bron == nil ? Stations.geenGetij(model.station) : L("Geen astronomisch getij voor dit meetpunt.")).font(.hoofd(14)).foregroundColor(Theme.dim)
            case .failed:
                Text(L("Ophalen bij Rijkswaterstaat lukte niet.")).font(.hoofd(14)).foregroundColor(Theme.err)
            case .ready:
                if let g = getij { tideInfo(g) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func tideInfo(_ g: GetijMaand.Info) -> some View {
        if !g.tidal {
            Text(L("Hier is nauwelijks getij (gemiddeld {0} cm).", g.mean))
                .font(.hoofd(14)).foregroundColor(Theme.dim)
        } else {
            RangeBarsView(info: g)
                .frame(height: 90)
                .padding(.bottom, 12)
            if let r = g.todayRange {
                let pct = Int((Double(r - g.mean) / Double(g.mean) * 100).rounded())
                (Text(L("Vandaag") + " ").foregroundColor(Theme.stn)
                    + Text("\(r) cm").foregroundColor(Theme.text)
                    + Text("   " + L("gemiddeld {0} cm", g.mean)).foregroundColor(Theme.dim)
                    + Text(pct == 0 ? "" : pct > 0 ? "  " + L("({0}% meer)", pct) : "  " + L("({0}% minder)", -pct))
                        .foregroundColor(Theme.dim))
                    .font(.hoofd(17, weight: .medium))
                    .padding(.vertical, 4)
            }
            tideDay(L("Springtij"), g.spring, g, Theme.meas)
            tideDay(L("Doodtij"), g.neap, g, Theme.astro)
            Text(L("verschil tussen hoog- en laagwater per dag volgens het astronomisch getij van Rijkswaterstaat; gemiddeld over {0} dagen", g.ranges.compactMap { $0 }.count))
                .font(.hoofd(13))
                .foregroundColor(Theme.dim)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
        }
    }

    private static var months: [String] {
        Taal.huidig == .en ? ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
            : ["jan", "feb", "mrt", "apr", "mei", "jun", "jul", "aug", "sep", "okt", "nov", "dec"]
    }

    /// "vandaag", "morgen" of "di 29 dec".
    static func dayText(_ i: Int, _ g: GetijMaand.Info) -> String {
        if i == g.today { return L("vandaag") }
        if i == g.today + 1 { return L("morgen") }
        let t = g.dayStarts[i] + 12 * 3600
        let c = Calendar.current.dateComponents([.day, .month], from: Date(timeIntervalSince1970: TimeInterval(t)))
        return "\(Format.weekday(t)) \(c.day ?? 0) \(months[((c.month ?? 1) - 1) % 12])"
    }

    @ViewBuilder
    private func tideDay(_ label: String, _ index: Int?, _ g: GetijMaand.Info, _ color: Color) -> some View {
        if let i = index {
            (Text(label).foregroundColor(color)
                + Text("   \(MoonScreen.dayText(i, g))").foregroundColor(Theme.text)
                + Text(g.ranges[i].map { "   \($0) cm" } ?? "").foregroundColor(Theme.dim))
                .font(.hoofd(17, weight: .medium))
                .padding(.vertical, 4)
        }
    }

    private func twilight(_ what: String, _ rs: Astro.RiseSet) -> some View {
        (Text(what).foregroundColor(Theme.stn)
            + Text("   ").foregroundColor(Theme.dim)
            + Text(rs.rise != 0 ? Format.clock(rs.rise) : "\u{2013}").foregroundColor(Theme.text)
            + Text(" " + L("tot") + " ").foregroundColor(Theme.dim)
            + Text(rs.set != 0 ? Format.clock(rs.set) : "\u{2013}").foregroundColor(Theme.text))
            .font(.hoofd(15, weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.vertical, 3)
    }

    private func daysUntil(_ phase: Double, _ target: Double) -> Double {
        var d = target - phase
        if d < 0 { d += 1 }
        return d * WaterData.synodic
    }

    private func riseSet(_ what: String, _ rs: Astro.RiseSet) -> some View {
        (Text(what).foregroundColor(Theme.stn)
            + Text("   " + L("op") + " ").foregroundColor(Theme.dim)
            + Text(rs.rise != 0 ? Format.clock(rs.rise) : "\u{2013}").foregroundColor(Theme.text)
            + Text("   " + L("onder") + " ").foregroundColor(Theme.dim)
            + Text(rs.set != 0 ? Format.clock(rs.set) : "\u{2013}").foregroundColor(Theme.text))
            .font(.hoofd(17, weight: .medium))
            .padding(.vertical, 4)
    }

    private func key(_ color: Color, _ lijn: Lijn, _ text: String) -> some View {
        HStack(spacing: 6) {
            Swatch(color: color, lijn: lijn)
            Text(text).font(.hoofd(13)).foregroundColor(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
