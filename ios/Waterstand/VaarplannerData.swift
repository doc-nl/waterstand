import Foundation

/// Ophalen van de gegevens voor de vaarplanner. Alles openbaar, zonder account of sleutel:
/// - stroomverwachting van Rijkswaterstaat (RWSOS, "rws eindverwachting", elke 10 minuten, ca. 4 dagen);
/// - verwachte waterstand Dordrecht (Waterwebservices, zoals de rest van de app);
/// - windverwachting van Open-Meteo (uurwaarden).
enum VaarplannerData {
    static let rwsos = "https://rwsos.rws.nl/wb-api/dd/2.0/timeseries"
    static let levelStation = "dordrecht.oudemaas.benedenmerwede"

    struct FetchError: Error {
        let message: String
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 60
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    private static func isoZ(_ t: Int) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(t)))
    }

    private static func parseZ(_ s: String) -> Int? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: s) { return Int(d.timeIntervalSince1970) }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return Int(d.timeIntervalSince1970) }
        return WaterData.parseIsoTime(s)
    }

    /// Vervanger als een stroompunt niet te krijgen is: het dichtstbijzijnde andere punt.
    /// Het teken van de eb wordt uit de eigen reeks bepaald, dus een ander teken is geen probleem.
    static let substitute = ["pape": "DORD", "DORD": "pape", "SGRA": "DORD"]
    static let stationNames = ["pape": "Beneden-Merwede", "DORD": "Oude Maas", "SGRA": "Dordtsche Kil"]

    static func fetch(now: Int) async throws -> Vaarplanner.Input {
        var d = Vaarplanner.Input()
        d.fetchedAt = now
        // Eén punt dat (even) niet antwoordt mag niet de hele planner laten falen.
        var failed: [String: String] = [:]
        await withTaskGroup(of: (String, Result<Vaarplanner.Series, FetchError>).self) { group in
            for code in Vaarplanner.stationCodes {
                group.addTask { (code, await currentWithRetry(code, now: now)) }
            }
            for await (code, r) in group {
                switch r {
                case .success(let s): d.current[code] = s
                case .failure(let e): failed[code] = e.message
                }
            }
        }
        if failed.count == Vaarplanner.stationCodes.count {
            throw FetchError(message: failed[Vaarplanner.stationCodes[0]] ?? "geen stroomverwachting")
        }
        for code in Vaarplanner.stationCodes where d.current[code] == nil {
            let name = stationNames[code] ?? code
            // 1. de laatst opgehaalde verwachting, als die nog ver genoeg vooruit reikt
            if let c = SeriesCache.load(code), let last = c.series.last, last >= now + 24 * 3600 {
                d.current[code] = c.series
                d.notes.append("Stroom \(name): RWS gaf geen antwoord, verwachting van \(PlannerFormat.dayClock(c.savedAt)) gebruikt.")
            // 2. anders het buurpunt
            } else if let sub = substitute[code], let s = d.current[sub] {
                d.current[code] = s
                d.notes.append("Stroom \(name): RWS gaf geen antwoord, geschat met \(stationNames[sub] ?? sub).")
            }
        }
        // Waterstand en wind zijn handig maar niet nodig: zonder rekent de planner door.
        d.level = (try? await level(now: now)) ?? Vaarplanner.Series()
        d.wind = (try? await wind()) ?? Vaarplanner.Wind()
        return d
    }

    /// Haalt één stroompunt op, met twee nieuwe pogingen bij een fout (RWSOS geeft soms een
    /// leeg of afgebroken antwoord). Een goede reeks wordt bewaard als reserve.
    static func currentWithRetry(_ code: String, now: Int) async -> Result<Vaarplanner.Series, FetchError> {
        var lastError = FetchError(message: "stroom \(code): geen antwoord")
        for attempt in 0..<3 {
            if attempt > 0 {
                try? await Task.sleep(nanoseconds: UInt64(attempt) * 800_000_000)
            }
            if Task.isCancelled { break }
            do {
                let s = try await current(code, now: now)
                SeriesCache.save(code, s, now: now)
                return .success(s)
            } catch let e as FetchError {
                lastError = e
            } catch {
                lastError = FetchError(message: "stroom \(code): \(error.localizedDescription)")
            }
        }
        return .failure(lastError)
    }

    /// Stroomverwachting van één RWSOS-meetpunt, in m/s.
    static func current(_ code: String, now: Int) async throws -> Vaarplanner.Series {
        var c = URLComponents(string: rwsos)!
        c.queryItems = [
            URLQueryItem(name: "observationTypeId", value: "SV"),
            URLQueryItem(name: "sourceName", value: "h_6"),
            URLQueryItem(name: "locationCode", value: code),
            URLQueryItem(name: "startTime", value: isoZ(now - 3600)),
            URLQueryItem(name: "endTime", value: isoZ(now + 6 * 86400)),
        ]
        var req = URLRequest(url: c.url!)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw FetchError(message: "stroom \(code): HTTP \(status)") }
        guard let doc = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let results = doc["results"] as? [[String: Any]] else {
            throw FetchError(message: "stroom \(code): onleesbaar antwoord")
        }
        var pairs: [(Int, Double)] = []
        // Niet alleen het eerste resultaat: soms staat er een leeg resultaat voor.
        for r in results {
            for e in (r["events"] as? [[String: Any]]) ?? [] {
                guard let ts = e["timeStamp"] as? String, let t = parseZ(ts) else { continue }
                let v: Double?
                if let n = e["value"] as? NSNumber { v = n.doubleValue }
                else if let str = e["value"] as? String { v = Double(str) }
                else { v = nil }
                guard let v, v.isFinite, abs(v) < 10 else { continue }
                pairs.append((t, v))
            }
        }
        pairs.sort { $0.0 < $1.0 }
        var s = Vaarplanner.Series()
        for p in pairs where p.0 != s.t.last {
            s.t.append(p.0)
            s.v.append(p.1)
        }
        if s.isEmpty { throw FetchError(message: "stroom \(code): geen verwachting") }
        return s
    }

    /// Verwachte waterstand Dordrecht in m NAP.
    static func level(now: Int) async throws -> Vaarplanner.Series {
        var req = URLRequest(url: Rws.urlWaarnemingen)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = Rws.requestBody(levelStation, WaterData.verwachting, now - 3600, now + 4 * 86400)
        let (data, resp) = try await session.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let doc = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let lijst = doc["WaarnemingenLijst"] as? [[String: Any]] else { return Vaarplanner.Series() }
        var pairs: [(Int, Double)] = []
        for w in lijst {
            for m in (w["MetingenLijst"] as? [[String: Any]]) ?? [] {
                guard let mw = m["Meetwaarde"] as? [String: Any],
                      let num = mw["Waarde_Numeriek"] as? NSNumber,
                      let tijd = m["Tijdstip"] as? String,
                      let t = WaterData.parseIsoTime(tijd), num.doubleValue < 9000 else { continue }
                pairs.append((t, num.doubleValue / 100))
            }
        }
        pairs.sort { $0.0 < $1.0 }
        var s = Vaarplanner.Series()
        for p in pairs {
            s.t.append(p.0)
            s.v.append(p.1)
        }
        return s
    }

    /// Windverwachting per uur (Open-Meteo, beste model voor de plek; in Nederland o.a. KNMI).
    static func wind() async throws -> Vaarplanner.Wind {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(Vaarplanner.lat)),
            URLQueryItem(name: "longitude", value: String(Vaarplanner.lon)),
            URLQueryItem(name: "hourly", value: "wind_speed_10m,wind_direction_10m,wind_gusts_10m"),
            URLQueryItem(name: "wind_speed_unit", value: "ms"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "past_hours", value: "2"),
            URLQueryItem(name: "forecast_days", value: "6"),
        ]
        let (data, resp) = try await session.data(from: c.url!)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let doc = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let h = doc["hourly"] as? [String: Any],
              let time = h["time"] as? [NSNumber],
              let sp = h["wind_speed_10m"] as? [Any],
              let dir = h["wind_direction_10m"] as? [Any],
              let gu = h["wind_gusts_10m"] as? [Any] else { return Vaarplanner.Wind() }
        var w = Vaarplanner.Wind()
        for i in time.indices where i < sp.count && i < dir.count && i < gu.count {
            guard let s = (sp[i] as? NSNumber)?.doubleValue, let d = (dir[i] as? NSNumber)?.doubleValue else { continue }
            w.t.append(time[i].intValue)
            w.speed.append(s)
            w.dirFrom.append(d)
            w.gust.append((gu[i] as? NSNumber)?.doubleValue ?? s)
        }
        return w
    }
}

/// Laatste goede stroomverwachting per punt, als reserve wanneer RWSOS even niet antwoordt.
enum SeriesCache {
    struct Stored: Codable {
        let savedAt: Int
        let t: [Int]
        let v: [Double]
    }

    private static func url(_ code: String) -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("vaarplanner-stroom-\(code).json")
    }

    static func save(_ code: String, _ s: Vaarplanner.Series, now: Int) {
        guard let u = url(code),
              let data = try? JSONEncoder().encode(Stored(savedAt: now, t: s.t, v: s.v)) else { return }
        try? data.write(to: u, options: .atomic)
    }

    static func load(_ code: String) -> (savedAt: Int, series: Vaarplanner.Series)? {
        guard let u = url(code), let data = try? Data(contentsOf: u),
              let st = try? JSONDecoder().decode(Stored.self, from: data),
              st.t.count == st.v.count, !st.t.isEmpty else { return nil }
        var s = Vaarplanner.Series()
        s.t = st.t
        s.v = st.v
        return (st.savedAt, s)
    }
}
