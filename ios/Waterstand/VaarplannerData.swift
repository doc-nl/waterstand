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

    static func fetch(now: Int) async throws -> Vaarplanner.Input {
        var d = Vaarplanner.Input()
        d.fetchedAt = now
        try await withThrowingTaskGroup(of: (String, Vaarplanner.Series).self) { group in
            for code in Vaarplanner.stationCodes {
                group.addTask { (code, try await current(code, now: now)) }
            }
            for try await (code, s) in group { d.current[code] = s }
        }
        // Waterstand en wind zijn handig maar niet nodig: zonder rekent de planner door.
        d.level = (try? await level(now: now)) ?? Vaarplanner.Series()
        d.wind = (try? await wind()) ?? Vaarplanner.Wind()
        return d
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
        let (data, resp) = try await session.data(from: c.url!)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw FetchError(message: "stroom \(code): HTTP \(status)") }
        guard let doc = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let results = doc["results"] as? [[String: Any]],
              let events = results.first?["events"] as? [[String: Any]] else {
            throw FetchError(message: "stroom \(code): onleesbaar antwoord")
        }
        var s = Vaarplanner.Series()
        for e in events {
            guard let ts = e["timeStamp"] as? String, let t = parseZ(ts),
                  let v = (e["value"] as? NSNumber)?.doubleValue else { continue }
            s.t.append(t)
            s.v.append(v)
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
