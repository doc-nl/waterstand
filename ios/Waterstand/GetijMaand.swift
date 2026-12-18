import Foundation

/// Getijverschil per dag, een maand vooruit, uit het astronomisch getij van Rijkswaterstaat:
/// vandaag tegenover gemiddeld, en de eerstvolgende springtij- en doodtijdag bij dit meetpunt.
/// Die vallen een paar dagen na nieuwe/volle maan en de kwartieren, en hoeveel precies
/// verschilt per plek; daarom uit het getij zelf in plaats van uit de maanstand.
enum GetijMaand {
    /// Dagen terug (om een springtij van gisteren niet voor een van vandaag te houden) en vooruit.
    static let daysBack = 5
    static let daysAhead = 30

    struct Info {
        let code: String
        /// Begin (lokale middernacht) van elke dag; `ranges` hoort erbij.
        let dayStarts: [Int]
        /// Gemiddeld getijverschil per dag in cm (hoogwater min laagwater), nil als onbekend.
        let ranges: [Int?]
        /// Index van vandaag in `dayStarts`.
        let today: Int
        /// Gemiddeld getijverschil over alle bekende dagen (ongeveer een maancyclus).
        let mean: Int
        /// Index van de eerstvolgende springtij- en doodtijdag (vandaag of later), of nil.
        let spring: Int?
        let neap: Int?

        var todayRange: Int? { ranges[today] }
        /// Te weinig getij om over springtij en doodtij te praten (bovenrivieren, meren).
        var tidal: Bool { mean >= 10 }
    }

    static let slot = 600

    /// Zet de dagen van de getijkalender (getijverschil, springtij en doodtij) op de dagen vanaf
    /// `dayStarts[0]`; `dayStarts` heeft één element meer dan het aantal dagen. Zo noemen
    /// maanscherm, hoofdscherm en kalender altijd dezelfde dag.
    static func compute(code: String, dayStarts: [Int], today: Int, days: [GetijKalender.Day]) -> Info? {
        let n = dayStarts.count - 1
        guard n > 0, today >= 0, today < n else { return nil }
        var byStart: [Int: GetijKalender.Day] = [:]
        for d in days { byStart[d.start] = d }
        let found = (0..<n).map { byStart[dayStarts[$0]] }
        let ranges = found.map { $0?.range }
        let known = ranges.compactMap { $0 }
        guard known.count >= 7 else { return nil }
        let mean = Int((Double(known.reduce(0, +)) / Double(known.count)).rounded())
        return Info(code: code, dayStarts: Array(dayStarts.prefix(n)), ranges: ranges, today: today, mean: mean,
                    spring: (today..<n).first(where: { found[$0]?.spring == true }),
                    neap: (today..<n).first(where: { found[$0]?.neap == true }))
    }

    /// Zet een antwoord van Rijkswaterstaat op het raster vanaf `t0`.
    static func parse(_ payload: Data, t0: Int, count: Int) -> [Int]? {
        guard let doc = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] else { return nil }
        var out = [Int](repeating: WaterData.noValue, count: count)
        guard let lijst = doc["WaarnemingenLijst"] as? [[String: Any]] else { return out }
        for w in lijst {
            guard let metingen = w["MetingenLijst"] as? [[String: Any]] else { continue }
            for m in metingen {
                guard let mw = m["Meetwaarde"] as? [String: Any],
                      let num = mw["Waarde_Numeriek"] as? NSNumber,
                      let tijd = m["Tijdstip"] as? String,
                      let t = WaterData.parseIsoTime(tijd) else { continue }
                let i = (t - t0) / slot
                if (t - t0) % slot == 0 && i >= 0 && i < count {
                    out[i] = Int(num.doubleValue.rounded())
                }
            }
        }
        return out
    }

    /// Begin van elke dag van `daysBack` terug tot `daysAhead` vooruit, plus het eind van de laatste.
    static func dayStarts(now: Int, calendar: Calendar = .current) -> [Int] {
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(now)))
        return (-daysBack...daysAhead).map { k in
            Int((calendar.date(byAdding: .day, value: k, to: today) ?? today.addingTimeInterval(Double(k) * 86400))
                .timeIntervalSince1970)
        }
    }

    @MainActor private static var cache: [String: Info] = [:]

    /// Haalt de maanden van de getijkalender op die de dagen raken (klein, en daarna op schijf) en
    /// zet het getijverschil per dag op een rij. nil als er geen getij is.
    @MainActor
    static func load(code: String, msl: Bool, now: Int, calendar cal: Calendar = .current) async throws -> Info? {
        let starts = dayStarts(now: now, calendar: cal)
        let key = "\(code)|\(starts[daysBack])"
        if let c = cache[key] { return c }
        var days: [GetijKalender.Day] = []
        let first = Date(timeIntervalSince1970: TimeInterval(starts[0]))
        var c = cal.dateComponents([.year, .month], from: first)
        while let y = c.year, let m = c.month,
              let monthStart = cal.date(from: DateComponents(year: y, month: m, day: 1)),
              Int(monthStart.timeIntervalSince1970) < starts[starts.count - 1] {
            if let mo = try await GetijKalender.month(code: code, msl: msl, year: y, month: m, calendar: cal) {
                days += mo.days
            }
            c = m == 12 ? DateComponents(year: y + 1, month: 1) : DateComponents(year: y, month: m + 1)
        }
        let info = compute(code: code, dayStarts: starts, today: daysBack, days: days)
        if let info { cache[key] = info }
        return info
    }
}
