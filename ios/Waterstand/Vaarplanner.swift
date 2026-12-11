import Foundation

/// Rekenmodel van de vaarplanner: van de Prins Clausbrug (Wantijzijde) in Dordrecht naar de
/// monding van de Dordtsche Kil bij Bruggehof, en terug. De tocht wordt minuut voor minuut
/// "gevaren" met de stroomverwachting van Rijkswaterstaat per traject en de windverwachting.
enum Vaarplanner {

    // MARK: - Route

    struct Segment {
        let name: String
        let km: Double
        /// Code van het RWSOS-meetpunt voor de stroom; nil = geen gegevens, stilstaand water.
        let station: String?
        /// Kompasrichting (graden) waarheen de ebstroom op dit traject loopt.
        let ebbTo: Double
        /// Teken van de eb in de RWSOS-verwachting als het niet uit de data blijkt.
        let ebbSignDefault: Double
    }

    /// Trajecten van Dordrecht naar de Kilmonding. Lengtes zijn schattingen van de kaart.
    /// Het korte stukje Wantij vanaf de Prins Clausbrug telt niet mee (zie `wantijAt`).
    static let route: [Segment] = [
        Segment(name: "Beneden-Merwede", km: 1.0, station: "pape", ebbTo: 270, ebbSignDefault: 1),
        Segment(name: "Oude Maas", km: 4.0, station: "DORD", ebbTo: 235, ebbSignDefault: -1),
        Segment(name: "Dordtsche Kil", km: 9.0, station: "SGRA", ebbTo: 180, ebbSignDefault: -1),
    ]
    static let stationCodes = ["pape", "DORD", "SGRA"]

    /// Hoe ver de planner vooruit kijkt (vertrektijden).
    static let horizonHours = 48

    /// Stroom op het Wantij bij de Prins Clausbrug, geschat: het Wantij volgt het getij van de
    /// Beneden-Merwede (eb: water loopt het Wantij uit, vloed: het Wantij in).
    static func wantijAt(_ data: Input, _ t: Int) -> String? {
        guard let s = data.current["pape"], let v = s.value(at: t) else { return nil }
        let ebb = v * s.ebbSign(default: 1)
        if abs(ebb) < 0.05 { return "Wantij bij de Prins Clausbrug: stil water (kentering, geschat)" }
        return ebb > 0
            ? "Wantij bij de Prins Clausbrug: eb, het water loopt naar de Merwede (geschat)"
            : "Wantij bij de Prins Clausbrug: vloed, het water loopt het Wantij in (geschat)"
    }
    static var routeKm: Double { route.reduce(0) { $0 + $1.km } }

    /// Plaats voor wind en zon: midden op de route.
    static let lat = 51.78, lon = 4.64

    // MARK: - Prins Hendrikbrug (Wantij)

    /// Doorvaarthoogte gesloten (beweegbaar deel) bij het referentiepeil.
    static let bridgeClearance = 4.2
    /// Bediening op afroep (om xx:10 en xx:40), in minuten na middernacht, plaatselijke tijd.
    static let bridgeWindows = [(8 * 60, 12 * 60), (12 * 60 + 30, 18 * 60), (18 * 60 + 30, 21 * 60 + 30)]

    static func bridgeOperates(_ t: Int) -> Bool {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: TimeInterval(t)))
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return bridgeWindows.contains { m >= $0.0 && m < $0.1 }
    }

    // MARK: - Gegevens

    /// Tijdreeks met lineaire interpolatie; nil buiten de reeks.
    struct Series {
        var t: [Int] = []
        var v: [Double] = []

        var isEmpty: Bool { t.isEmpty }
        var first: Int? { t.first }
        var last: Int? { t.last }

        func value(at time: Int) -> Double? {
            guard let f = t.first, let l = t.last, time >= f, time <= l else { return nil }
            var lo = 0, hi = t.count - 1
            while hi - lo > 1 {
                let mid = (lo + hi) / 2
                if t[mid] <= time { lo = mid } else { hi = mid }
            }
            if t[hi] == t[lo] { return v[lo] }
            let f2 = Double(time - t[lo]) / Double(t[hi] - t[lo])
            return v[lo] + (v[hi] - v[lo]) * f2
        }

        /// Teken van de eb: in rivieren duurt de eb langer dan de vloed.
        func ebbSign(default d: Double) -> Double {
            var pos = 0, neg = 0
            for x in v {
                if x > 0.05 { pos += 1 } else if x < -0.05 { neg += 1 }
            }
            if pos == neg { return d }
            return pos > neg ? 1 : -1
        }
    }

    struct Wind {
        var t: [Int] = []
        var speed: [Double] = []  // m/s
        var gust: [Double] = []   // m/s
        var dirFrom: [Double] = []  // graden, waar de wind vandaan komt

        func at(_ time: Int) -> (speed: Double, gust: Double, from: Double)? {
            guard let f = t.first, let l = t.last, time >= f - 1800, time <= l + 1800 else { return nil }
            var best = 0
            for i in t.indices where abs(t[i] - time) < abs(t[best] - time) { best = i }
            return (speed[best], gust[best], dirFrom[best])
        }
    }

    struct Input {
        var current: [String: Series] = [:]
        var level = Series()  // verwachte waterstand Dordrecht in m NAP
        var wind = Wind()
        var fetchedAt = 0
        /// Meldingen over ontbrekende gegevens die de planner heeft opgevangen.
        var notes: [String] = []
    }

    // MARK: - Instellingen

    struct Settings {
        var speedKmh = 10.0
        var boatHeight = 1.5
        var refLevel = 1.97  // m NAP, referentiepeil van de doorvaarthoogte
        var windAgainstBft = 4
        var windAnyBft = 5
    }

    // MARK: - Tocht

    enum Direction { case toKil, toDordrecht }

    enum Rating: Int, Comparable {
        case good = 0, fair = 1, poor = 2
        static func < (a: Rating, b: Rating) -> Bool { a.rawValue < b.rawValue }
    }

    struct Leg {
        let segment: Segment
        let start: Int
        let end: Int
        /// Gemiddelde stroom langs de vaarrichting in m/s (+ = mee, − = tegen); nil = geen gegevens.
        let along: Double?
        let windBft: Int?
        let windFrom: Double?
        let windAgainst: Bool
        let tooStrong: Bool
    }

    struct Trip: Identifiable {
        let depart: Int
        let arrive: Int
        let legs: [Leg]
        var warnings: [String] = []
        var rating = Rating.good
        var dark = false
        var bridgeTime = 0
        var bridgeOpen = true
        var bridgeClearance: Double?

        var id: Int { depart }
        var minutes: Int { (arrive - depart + 30) / 60 }
    }

    static func bft(_ ms: Double) -> Int {
        let limits = [0.3, 1.6, 3.4, 5.5, 8.0, 10.8, 13.9, 17.2, 20.8, 24.5, 28.5, 32.7]
        var b = 0
        for l in limits where ms >= l { b += 1 }
        return b
    }

    static func compass(_ deg: Double) -> String {
        let names = ["N", "NO", "O", "ZO", "Z", "ZW", "W", "NW"]
        let i = Int(((deg.truncatingRemainder(dividingBy: 360) + 360 + 22.5) / 45).rounded(.down)) % 8
        return names[i]
    }

    static func angleDiff(_ a: Double, _ b: Double) -> Double {
        let d = abs((a - b).truncatingRemainder(dividingBy: 360))
        return d > 180 ? 360 - d : d
    }

    /// Vaart de route vanaf `depart`. Nil als de verwachting niet ver genoeg reikt.
    static func trip(_ data: Input, _ s: Settings, _ dir: Direction, depart: Int) -> Trip? {
        let v = s.speedKmh / 3.6
        let segs = dir == .toKil ? route : Array(route.reversed())
        var t = Double(depart)
        var legs: [Leg] = []
        for seg in segs {
            let series = seg.station.flatMap { data.current[$0] }
            if seg.station != nil && (series == nil || series!.isEmpty) { return nil }
            let sign = series?.ebbSign(default: seg.ebbSignDefault) ?? 1
            var remaining = seg.km * 1000
            let start = t
            var sumAlong = 0.0, n = 0
            var tooStrong = false
            while remaining > 0 {
                var along = 0.0
                if let series {
                    guard let cur = series.value(at: Int(t)) else { return nil }
                    let ebb = cur * sign
                    along = dir == .toKil ? ebb : -ebb
                }
                sumAlong += along
                n += 1
                var gs = v + along
                if gs < 0.5 {
                    gs = 0.5
                    tooStrong = true
                }
                if gs * 60 >= remaining {
                    t += remaining / gs
                    remaining = 0
                } else {
                    remaining -= gs * 60
                    t += 60
                }
                if t - Double(depart) > 12 * 3600 { return nil }
            }
            let mid = Int((start + t) / 2)
            let avg = series == nil ? nil : sumAlong / Double(max(1, n))
            var bftV: Int?, from: Double?, against = false
            if let w = data.wind.at(mid) {
                bftV = bft(w.speed)
                from = w.from
                if let a = avg, abs(a) >= 0.2 {
                    // richting waarheen de stroom loopt; wind tegen stroom = wind komt uit die richting
                    let ebbFlows = (a > 0) == (dir == .toKil)
                    let flowTo = ebbFlows ? seg.ebbTo : (seg.ebbTo + 180).truncatingRemainder(dividingBy: 360)
                    against = angleDiff(w.from, flowTo) <= 60
                }
            }
            legs.append(Leg(segment: seg, start: Int(start), end: Int(t), along: avg,
                            windBft: bftV, windFrom: from, windAgainst: against, tooStrong: tooStrong))
        }
        var trip = Trip(depart: depart, arrive: Int(t), legs: legs)

        // Prins Hendrikbrug ligt bij het startpunt in Dordrecht
        trip.bridgeTime = dir == .toKil ? depart : trip.arrive
        trip.bridgeOpen = bridgeOperates(trip.bridgeTime)
        if let lvl = data.level.value(at: trip.bridgeTime) {
            trip.bridgeClearance = bridgeClearance + (s.refLevel - lvl)
        }
        return trip
    }

    /// Alle vertrektijden in stappen van 10 minuten, met beoordeling.
    static func trips(_ data: Input, _ s: Settings, _ dir: Direction, from: Int) -> [Trip] {
        var out: [Trip] = []
        var t = (from + 599) / 600 * 600
        let end = from + horizonHours * 3600
        while t < end {
            if let tr = trip(data, s, dir, depart: t) { out.append(tr) } else if !out.isEmpty { break }
            t += 600
        }
        guard let fastest = out.map(\.minutes).min() else { return out }
        for i in out.indices { rate(&out[i], fastest, data, s) }
        return out
    }

    private static func rate(_ tr: inout Trip, _ fastest: Int, _ data: Input, _ s: Settings) {
        var r = Rating.good
        var w: [String] = []
        // Beoordeling op extra vaartijd t.o.v. de snelste tocht in de komende 48 uur
        let extra = tr.minutes - fastest
        if extra > 45 { r = .poor } else if extra > 20 { r = .fair }

        if tr.legs.contains(where: \.tooStrong) {
            r = .poor
            w.append("Stroom tegen is sterker dan de boot vaart")
        }
        let maxBft = tr.legs.compactMap(\.windBft).max() ?? 0
        if maxBft >= s.windAnyBft {
            r = .poor
            w.append("Wind \(maxBft) Bft")
        } else if let leg = tr.legs.first(where: { $0.windAgainst && ($0.windBft ?? 0) >= s.windAgainstBft }) {
            r = max(r, .fair)
            w.append("Wind tegen stroom op \(leg.segment.name) (\(leg.windBft ?? 0) Bft)")
        }
        if let c = tr.bridgeClearance, s.boatHeight > c {
            if !tr.bridgeOpen {
                r = .poor
                w.append("Prins Hendrikbrug draait dan niet en de doorvaarthoogte is "
                         + String(format: "%.1f", c).replacingOccurrences(of: ".", with: ",") + " m")
            } else {
                w.append("Prins Hendrikbrug moet open (op afroep, om xx:10 en xx:40)")
            }
        }
        let sun1 = Astro.sun(tr.depart, lat, lon), sun2 = Astro.sun(tr.arrive, lat, lon)
        let darkStart = sun1.rise > 0 && sun1.set > 0 && (tr.depart < sun1.rise || tr.depart > sun1.set)
        let darkEnd = sun2.rise > 0 && sun2.set > 0 && (tr.arrive < sun2.rise || tr.arrive > sun2.set)
        if darkStart || darkEnd {
            tr.dark = true  // de nacht staat grijs in de grafiek; geen slechtere kleur
            w.append(darkStart && darkEnd ? "In het donker" : "Deels in het donker")
        }
        tr.rating = r
        tr.warnings = w
    }

    /// Laatste vertrektijd waarmee je uiterlijk om `target` aankomt.
    static func latestDeparture(_ trips: [Trip], arriveBy target: Int) -> Trip? {
        trips.last { $0.arrive <= target }
    }

    /// Beste tocht met vertrek tussen `from` en `to`: eerst de kleur, dan de snelste, dan de vroegste.
    /// Met `daylightOnly` alleen tochten die helemaal bij daglicht vallen.
    static func best(_ trips: [Trip], from: Int, to: Int, daylightOnly: Bool = false) -> Trip? {
        let pool = trips.filter { $0.depart >= from && $0.depart <= to && (!daylightOnly || !$0.dark) }
        guard let fastest = pool.min(by: { ($0.rating, $0.minutes, $0.depart) < ($1.rating, $1.minutes, $1.depart) })
        else { return nil }
        // Het dal is vaak 1,5 à 2 uur vrijwel vlak. Neem dan het midden van het dal, niet het
        // vroegste vertrek: zo schuift de tijd elke dag mee met het getij.
        let run = plateau(pool, around: fastest)
        return run[run.count / 2]
    }

    /// Aaneengesloten reeks vertrektijden rond `trip` met dezelfde kleur en hooguit
    /// `slackMinutes` langer onderweg dan `trip`.
    static func plateau(_ trips: [Trip], around trip: Trip, slackMinutes: Int = 1) -> [Trip] {
        let sorted = trips.sorted { $0.depart < $1.depart }
        guard let i = sorted.firstIndex(where: { $0.depart == trip.depart }) else { return [trip] }
        func ok(_ t: Trip) -> Bool { t.rating == trip.rating && t.minutes <= trip.minutes + slackMinutes }
        var lo = i, hi = i
        while lo > 0, ok(sorted[lo - 1]), sorted[lo].depart - sorted[lo - 1].depart <= 15 * 60 { lo -= 1 }
        while hi < sorted.count - 1, ok(sorted[hi + 1]), sorted[hi + 1].depart - sorted[hi].depart <= 15 * 60 { hi += 1 }
        return Array(sorted[lo...hi])
    }

    /// Valt het vertrek vlak na zonsopkomst (binnen 20 minuten)? Dan is het vroegste vertrek bij
    /// daglicht gekozen en niet het getij.
    static func justAfterSunrise(_ t: Int) -> Bool {
        let sun = Astro.sun(t, lat, lon)
        return sun.rise > 0 && t >= sun.rise && t - sun.rise <= 20 * 60
    }
}
