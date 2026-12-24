import Foundation

/// Astronomische getijkalender: hoog- en laagwater per dag voor een zelf te kiezen datum, met
/// getijverschil, springtij en doodtij. Bron: het astronomisch getij van Rijkswaterstaat (alleen zon
/// en maan). Rijkswaterstaat levert daarvan ook kant-en-klare hoog- en laagwatertijden op de minuut
/// ("Getijextreem berekend", groepering GETETBRKD2; op zee in MSL: GETETBRKDMSL2), zo'n 40 kB per
/// maand. Getest 11 dec 2026: beschikbaar tot en met 31 december 2027 en jaren terug.
/// Waar die extremen ontbreken, worden ze uit het astronomisch getij per 10 minuten gehaald.
enum GetijKalender {
    /// Hoog- of laagwater: tijd (epoch-seconden), hoogte in cm.
    struct Extreme: Codable, Hashable, Sendable {
        let t: Int
        let cm: Int
        let high: Bool
    }

    struct Day: Identifiable {
        /// Lokale middernacht.
        let start: Int
        let end: Int
        let extremes: [Extreme]
        /// Getijverschil (hoogwater min laagwater, zie dayRange), nil als onbekend.
        let range: Int?
        let spring: Bool
        let neap: Bool
        /// Maanfase die op deze dag valt (0 nieuw, 0,25 eerste kwartier, 0,5 vol, 0,75 laatste), of nil.
        let quarter: Double?

        var id: Int { start }
        var noon: Int { start + (end - start) / 2 }
    }

    struct Month {
        let year: Int, month: Int
        let days: [Day]
        /// Gemiddeld getijverschil over de maand (en de dagen eromheen).
        let mean: Int
        /// Te weinig getij om over springtij en doodtij te praten (bovenrivieren, meren).
        var tidal: Bool { mean >= 10 }
    }

    /// Dagen extra aan weerszijden: springtij en doodtij vergelijken een dag met vier dagen ervoor en erna.
    static let marginDays = 6
    static let slot = 600

    // MARK: - Ophalen

    @MainActor private static var memory: [String: [Extreme]] = [:]
    @MainActor private static var curves: [String: [Int]] = [:]

    /// De maand voor dit meetpunt, of nil als Rijkswaterstaat er (nog) geen astronomisch getij van heeft.
    @MainActor
    static func month(code: String, msl: Bool, year: Int, month: Int, calendar cal: Calendar = .current) async throws -> Month? {
        guard let first = cal.date(from: DateComponents(year: year, month: month, day: 1)),
              let n = cal.range(of: .day, in: .month, for: first)?.count else { return nil }
        let starts = (-marginDays...(n + marginDays)).map { k in
            Int((cal.date(byAdding: .day, value: k, to: first) ?? first).timeIntervalSince1970)
        }
        let from = starts[0], to = starts[starts.count - 1]
        let key = String(format: "%@_%04d-%02d", code, year, month)
        var ex = memory[key] ?? Store.load(key)
        if ex == nil {
            ex = try await fetchExtremes(code: code, msl: msl, from: from, to: to)
            // Alleen bewaren als de maand helemaal gedekt is: loopt het getij van Rijkswaterstaat
            // nog niet tot het eind, dan later opnieuw ophalen
            if let e = ex, let last = e.last, last.t >= starts[marginDays + n] { Store.save(e, key: key) }
        }
        guard let all = ex, !all.isEmpty else { return nil }
        // Alleen getij in de dagen ervoor of erna (zoals januari als het getij tot eind december
        // gaat): deze maand zelf heeft geen getij
        guard all.contains(where: { $0.t >= starts[marginDays] && $0.t < starts[marginDays + n] }) else { return nil }
        memory[key] = all
        return build(year: year, month: month, extremes: all, dayStarts: starts, calendar: cal)
    }

    /// Astronomisch getij per 10 minuten van een dag (voor de lijn op het dagscherm), of nil.
    @MainActor
    static func curve(code: String, from: Int, to: Int) async throws -> [Int]? {
        let key = "\(code)|\(from)"
        if let c = curves[key] { return c }
        let req = Rws.request(Rws.requestBody(code, WaterData.astronomisch, from, to))
        guard let data = try await Rws.post(req, label: "astronomisch") else { return nil }
        let count = (to - from) / slot + 1
        guard let values = GetijMaand.parse(data, t0: from, count: count),
              values.contains(where: { $0 != WaterData.noValue }) else { return nil }
        if curves.count > 60 { curves.removeAll() }
        curves[key] = values
        return values
    }

    private static func fetchExtremes(code: String, msl: Bool, from: Int, to: Int) async throws -> [Extreme]? {
        let body = extremesBody(code: code, msl: msl, from: from, to: to)
        if let data = try await Rws.post(Rws.request(body), label: "hoog- en laagwater"),
           let pts = points(data), pts.count >= 4 {
            return label(pts)
        }
        // Geen berekende extremen: zelf zoeken in het astronomisch getij per 10 minuten (ruim 1,5 MB)
        let req = Rws.request(Rws.requestBody(code, WaterData.astronomisch, from, to))
        guard let data = try await Rws.post(req, label: "astronomisch") else { return nil }
        let count = (to - from) / slot + 1
        return await Task.detached(priority: .userInitiated) { () -> [Extreme]? in
            guard let values = GetijMaand.parse(data, t0: from, count: count) else { return nil }
            return detect(values, t0: from)
        }.value
    }

    static func extremesBody(code: String, msl: Bool, from: Int, to: Int) -> Data {
        let body: [String: Any] = [
            "Locatie": ["Code": code],
            "AquoPlusWaarnemingMetadata": ["AquoMetadata": [
                "Compartiment": ["Code": "OW"],
                "Grootheid": ["Code": "WATHTE"],
                "Hoedanigheid": ["Code": msl ? "MSL" : "NAP"],
                "ProcesType": "astronomisch",
                "Groepering": ["Code": msl ? "GETETBRKDMSL2" : "GETETBRKD2"],
            ]],
            "Periode": [
                "Begindatumtijd": WaterData.formatIsoTime(from),
                "Einddatumtijd": WaterData.formatIsoTime(to),
            ],
        ]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }

    /// Tijd en hoogte uit een antwoord van Rijkswaterstaat, op volgorde.
    static func points(_ payload: Data) -> [(t: Int, cm: Int)]? {
        guard let doc = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] else { return nil }
        var out: [(t: Int, cm: Int)] = []
        for w in doc["WaarnemingenLijst"] as? [[String: Any]] ?? [] {
            for m in w["MetingenLijst"] as? [[String: Any]] ?? [] {
                guard let mw = m["Meetwaarde"] as? [String: Any],
                      let num = mw["Waarde_Numeriek"] as? NSNumber,
                      let tijd = m["Tijdstip"] as? String,
                      let t = WaterData.parseIsoTime(tijd) else { continue }
                out.append((t, Int(num.doubleValue.rounded())))
            }
        }
        out.sort { $0.t < $1.t }
        return out
    }

    /// Rijkswaterstaat zegt niet welke hoog en welke laag is: hoger dan de buren is hoogwater.
    static func label(_ p: [(t: Int, cm: Int)]) -> [Extreme] {
        p.indices.map { i in
            var nb: [Int] = []
            if i > 0 { nb.append(p[i - 1].cm) }
            if i + 1 < p.count { nb.append(p[i + 1].cm) }
            let avg = nb.isEmpty ? p[i].cm : nb.reduce(0, +) / nb.count
            return Extreme(t: p[i].t, cm: p[i].cm, high: p[i].cm > avg)
        }
    }

    /// Hoog- en laagwater in een reeks per 10 minuten: hoogste (laagste) punt binnen 3 uur ervoor
    /// en erna; bij een vlakke top telt het eerste punt.
    static func detect(_ v: [Int], t0: Int) -> [Extreme] {
        let w = 18
        var out: [Extreme] = []
        guard v.count > 2 * w else { return out }
        for i in w..<(v.count - w) {
            let x = v[i]
            guard x != WaterData.noValue else { continue }
            var isHigh = true, isLow = true
            for k in (i - w)...(i + w) where k != i {
                let o = v[k]
                if o == WaterData.noValue { isHigh = false; isLow = false; break }
                if k < i ? o >= x : o > x { isHigh = false }
                if k < i ? o <= x : o < x { isLow = false }
                if !isHigh && !isLow { break }
            }
            if isHigh || isLow { out.append(Extreme(t: t0 + i * slot, cm: x, high: isHigh)) }
        }
        return out
    }

    // MARK: - Rekenen

    static func build(year: Int, month: Int, extremes: [Extreme], dayStarts: [Int], calendar cal: Calendar) -> Month {
        let n = dayStarts.count - 1
        var perDay = [[Extreme]](repeating: [], count: n)
        var ranges = [Int?](repeating: nil, count: n)
        var d = 0
        for e in extremes {
            while d < n && e.t >= dayStarts[d + 1] { d += 1 }
            if d >= n { break }
            if e.t >= dayStarts[d] { perDay[d].append(e) }
        }
        let exact = (0..<n).map { dayRangeExact(extremes, from: dayStarts[$0], to: dayStarts[$0 + 1]) }
        for i in 0..<n { ranges[i] = exact[i].map { Int($0.rounded()) } }
        let known = ranges.compactMap { $0 }
        let total = Double(known.reduce(0, +))
        let mean = known.isEmpty ? 0 : Int((total / Double(known.count)).rounded())
        let tidal = mean >= 10
        let quarters = (0..<n).map { quarter(dayStarts[$0], dayStarts[$0 + 1]) }
        let (springs, neaps) = springNeap(ranges: exact, quarters: quarters)
        var days: [Day] = []
        for i in marginDays..<(n - marginDays) {
            days.append(Day(start: dayStarts[i], end: dayStarts[i + 1], extremes: perDay[i], range: ranges[i],
                            spring: tidal && springs.contains(i),
                            neap: tidal && neaps.contains(i),
                            quarter: quarters[i]))
        }
        return Month(year: year, month: month, days: days, mean: mean)
    }

    /// Halve getijperiode (6 u 10 min) voor en na elk uur waarover het getijverschil wordt bepaald.
    static let halfTide = 22200

    /// Getijverschil van een dag: voor elk heel uur het hoogste min het laagste getijextreem binnen een
    /// halve getijperiode ervoor en erna, gemiddeld over de dag (minstens 16 uren: bij een
    /// agger of lange eb ligt een hoog- of laagwater soms net buiten dat venster). Zo telt een agger,
    /// een dubbel laagwater of een dubbele hoogwaterkop maar één keer, en weegt een dag met twee hoge
    /// hoogwaters (dagelijkse ongelijkheid) niet zwaarder dan een dag met één. `extremes` op tijd gesorteerd.
    static func dayRangeExact(_ extremes: [Extreme], from start: Int, to end: Int) -> Double? {
        var sum = 0, count = 0
        var t = start + 1800
        while t < end {
            var hi: Int?, lo: Int?
            for e in extremes {
                if e.t < t - halfTide { continue }
                if e.t > t + halfTide { break }
                if e.high { hi = max(hi ?? e.cm, e.cm) } else { lo = min(lo ?? e.cm, e.cm) }
            }
            if let hi, let lo {
                sum += hi - lo
                count += 1
            }
            t += 3600
        }
        return count >= 16 ? Double(sum) / Double(count) : nil
    }

    /// `dayRangeExact` afgerond op hele cm.
    static func dayRange(_ extremes: [Extreme], from start: Int, to end: Int) -> Int? {
        dayRangeExact(extremes, from: start, to: end).map { Int($0.rounded()) }
    }

    /// Springtij: de dag met het grootste getijverschil vanaf nieuwe of volle maan en de vier dagen erna;
    /// bij gelijke waarden de laatste dag. Doodtij: de dag met het kleinste getijverschil vanaf eerste of
    /// laatste kwartier en de vier dagen erna; bij gelijke waarden de eerste dag. `ranges` is het
    /// onafgeronde getijverschil per dag.
    static func springNeap(ranges: [Double?], quarters: [Double?]) -> (Set<Int>, Set<Int>) {
        let n = ranges.count
        var springs = Set<Int>(), neaps = Set<Int>()
        for p in 0..<n {
            guard let q = quarters[p] else { continue }
            let spring = q == 0 || q == 0.5
            var best: Int?
            for i in p...min(p + 4, n - 1) {
                guard let v = ranges[i] else { continue }
                if let b = best, let bv = ranges[b], spring ? v < bv : v >= bv { continue }
                best = i
            }
            if let b = best { if spring { springs.insert(b) } else { neaps.insert(b) } }
        }
        return (springs, neaps)
    }

    /// Nieuwe maan, eerste kwartier, volle maan of laatste kwartier tussen `from` en `to`, of nil.
    static func quarter(_ from: Int, _ to: Int) -> Double? {
        let p0 = WaterData.moonPhase(from), p1 = WaterData.moonPhase(to)
        if p1 < p0 { return 0 }  // door nul: nieuwe maan
        for q in [0.25, 0.5, 0.75] where p0 < q && p1 >= q { return q }
        return nil
    }

    // MARK: - Bewaren

    /// Opgehaalde maanden blijven bewaard (astronomisch getij verandert niet), hoogstens `maxFiles`.
    enum Store {
        static let maxFiles = 48
        static let directory: URL = {
            let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            return base.appendingPathComponent("getijkalender", isDirectory: true)
        }()

        static func url(_ key: String) -> URL? {
            guard let name = Cache.fileName(key) else { return nil }
            return directory.appendingPathComponent(name)
        }

        static func load(_ key: String) -> [Extreme]? {
            guard let u = url(key), let data = try? Data(contentsOf: u) else { return nil }
            return try? PropertyListDecoder().decode([Extreme].self, from: data)
        }

        static func save(_ e: [Extreme], key: String) {
            guard let u = url(key) else { return }
            Task.detached(priority: .utility) {
                let fm = FileManager.default
                try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
                let enc = PropertyListEncoder()
                enc.outputFormat = .binary
                guard let data = try? enc.encode(e) else { return }
                try? data.write(to: u, options: .atomic)
                let files = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
                guard files.count > maxFiles else { return }
                let sorted = files.sorted {
                    let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return a < b
                }
                for f in sorted.prefix(files.count - maxFiles) { try? fm.removeItem(at: f) }
            }
        }
    }
}
