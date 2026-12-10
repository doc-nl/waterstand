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
    /// Halve getijperiode (6 u 12 min): het venster rond elk uur bevat één hoog- en één laagwater.
    static let halfWindowSlots = 37

    /// Rekent het getijverschil per dag uit een reeks op een raster van 10 minuten vanaf `t0`
    /// (ontbrekende waarden = WaterData.noValue). `dayStarts` heeft één element meer dan het
    /// aantal dagen: het laatste is het eind van de laatste dag.
    static func compute(code: String, t0: Int, values: [Int], dayStarts: [Int], today: Int) -> Info? {
        let n = dayStarts.count - 1
        guard n > 0, today >= 0, today < n else { return nil }
        var ranges = [Int?](repeating: nil, count: n)
        for d in 0..<n {
            var sum = 0, count = 0
            var t = dayStarts[d] + 1800
            while t < dayStarts[d + 1] {
                if let r = rangeAround(t, t0: t0, values: values) {
                    sum += r
                    count += 1
                }
                t += 3600
            }
            // Minstens 20 van de (meestal) 24 uren, anders is het daggemiddelde scheef
            if count >= 20 { ranges[d] = Int((Double(sum) / Double(count)).rounded()) }
        }
        let known = ranges.compactMap { $0 }
        guard known.count >= 7 else { return nil }
        let mean = Int((Double(known.reduce(0, +)) / Double(known.count)).rounded())

        // Over drie dagen gemiddeld, zodat het verschil tussen dag- en nachttij niet stoort
        var smooth = [Double?](repeating: nil, count: n)
        for d in 0..<n {
            let near = (max(0, d - 1)...min(n - 1, d + 1)).compactMap { ranges[$0] }
            if near.count >= 2 { smooth[d] = Double(near.reduce(0, +)) / Double(near.count) }
        }
        return Info(code: code, dayStarts: Array(dayStarts.prefix(n)), ranges: ranges, today: today,
                    mean: mean, spring: extreme(smooth, from: today, highest: true),
                    neap: extreme(smooth, from: today, highest: false))
    }

    /// Eerste dag vanaf `from` die de hoogste (of laagste) is van vier dagen ervoor tot vier erna.
    static func extreme(_ s: [Double?], from: Int, highest: Bool) -> Int? {
        let w = 4
        guard from < s.count else { return nil }
        for d in from..<s.count {
            guard let v = s[d], d - w >= 0, d + w < s.count else { continue }
            var best = true
            for k in (d - w)...(d + w) where k != d {
                guard let o = s[k] else { continue }
                // Bij gelijke waarden telt de eerste dag
                if highest ? (o > v || (o == v && k < d)) : (o < v || (o == v && k < d)) {
                    best = false
                    break
                }
            }
            if best { return d }
        }
        return nil
    }

    /// Hoogste min laagste waarde in een halve getijperiode voor en na `t`, of nil bij gaten.
    static func rangeAround(_ t: Int, t0: Int, values: [Int]) -> Int? {
        let c = (t - t0) / slot
        let a = c - halfWindowSlots, b = c + halfWindowSlots
        guard a >= 0, b < values.count else { return nil }
        var lo = Int.max, hi = Int.min, missing = 0
        for i in a...b {
            let v = values[i]
            if v == WaterData.noValue {
                missing += 1
                continue
            }
            lo = min(lo, v)
            hi = max(hi, v)
        }
        guard missing <= 6, hi >= lo else { return nil }
        return hi - lo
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

    /// Haalt het astronomisch getij van ruim een maand op (ongeveer 1,7 MB, één keer per dag per
    /// meetpunt; daarna uit het geheugen) en rekent het getijverschil uit. nil als er geen is.
    @MainActor
    static func load(code: String, now: Int) async throws -> Info? {
        let starts = dayStarts(now: now)
        let key = "\(code)|\(starts[daysBack])"
        if let c = cache[key] { return c }
        let margin = (halfWindowSlots + 1) * slot
        let t0 = (starts[0] - margin) / slot * slot
        let t1 = starts[starts.count - 1] + margin
        let req = Rws.request(Rws.requestBody(code, WaterData.astronomisch, t0, t1))
        guard let data = try await Rws.post(req, label: "astronomisch") else { return nil }
        let count = (t1 - t0) / slot + 1
        let info: Info? = await Task.detached(priority: .userInitiated) {
            guard let values = parse(data, t0: t0, count: count) else { return nil }
            return compute(code: code, t0: t0, values: values, dayStarts: starts, today: daysBack)
        }.value
        if let info { cache[key] = info }
        return info
    }
}
