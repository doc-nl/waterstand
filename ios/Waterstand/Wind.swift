import Foundation

/// Wind bij het meetpunt: windkracht (Beaufort), richting en stoten van Open-Meteo.
/// Open-Meteo kiest het beste weermodel voor de plek (in Nederland o.a. KNMI Harmonie).
/// De gegevens zijn CC BY 4.0: de app noemt Open-Meteo met een link (instellingen en details).
/// Werkt ook bij Belgische en Duitse meetpunten. Geen UIKit: dit bestand hoort ook bij de widget.
enum Wind {
    struct Hour: Codable, Sendable {
        let t: Int
        let speed: Double  // m/s, gemiddeld op 10 m hoogte
        let gust: Double   // m/s, stoten
        let from: Double   // graden, waar de wind vandaan komt
    }

    struct Info: Codable, Sendable {
        /// De huidige waarde (model, kwartierwaarde van Open-Meteo).
        let now: Hour
        /// Verwachting per uur voor de komende 24 uur.
        let hours: [Hour]
    }

    /// Haalt de wind op de plek van het meetpunt; nil als het niet lukt.
    static func fetch(lat: Double, lon: Double) async -> Info? {
        guard let url = url(lat: lat, lon: lon) else { return nil }
        do {
            let (data, resp) = try await Rws.session.data(from: url)
            guard (resp as? HTTPURLResponse)?.statusCode == 200, data.count <= Rws.maxResponseBytes else { return nil }
            return parse(data)
        } catch {
            return nil
        }
    }

    static func url(lat: Double, lon: Double) -> URL? {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        let vars = "wind_speed_10m,wind_direction_10m,wind_gusts_10m"
        c?.queryItems = [
            // Afgerond op 2 decimalen (ruim 1 km): meer is niet nodig voor het weermodel
            URLQueryItem(name: "latitude", value: String(format: "%.2f", lat)),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", lon)),
            URLQueryItem(name: "current", value: vars),
            URLQueryItem(name: "hourly", value: vars),
            URLQueryItem(name: "wind_speed_unit", value: "ms"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "forecast_hours", value: "25"),
        ]
        return c?.url
    }

    /// Leest het antwoord van Open-Meteo. Apart, zodat het zonder netwerk te testen is.
    static func parse(_ data: Data) -> Info? {
        guard let doc = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let cur = doc["current"] as? [String: Any],
              let ct = (cur["time"] as? NSNumber)?.intValue,
              let cs = (cur["wind_speed_10m"] as? NSNumber)?.doubleValue,
              let cd = (cur["wind_direction_10m"] as? NSNumber)?.doubleValue else { return nil }
        let cg = (cur["wind_gusts_10m"] as? NSNumber)?.doubleValue ?? cs
        var hours: [Hour] = []
        if let h = doc["hourly"] as? [String: Any],
           let time = h["time"] as? [NSNumber],
           let sp = h["wind_speed_10m"] as? [Any],
           let dir = h["wind_direction_10m"] as? [Any],
           let gu = h["wind_gusts_10m"] as? [Any] {
            for i in time.indices where i < sp.count && i < dir.count && i < gu.count {
                guard let s = (sp[i] as? NSNumber)?.doubleValue, let d = (dir[i] as? NSNumber)?.doubleValue else { continue }
                hours.append(Hour(t: time[i].intValue, speed: s, gust: (gu[i] as? NSNumber)?.doubleValue ?? s, from: d))
            }
        }
        return Info(now: Hour(t: ct, speed: cs, gust: max(cg, cs), from: cd), hours: hours)
    }

    // MARK: - Rekenen en opmaak

    /// Windkracht in Beaufort uit m/s (KNMI-grenzen).
    static func bft(_ ms: Double) -> Int {
        let limits = [0.3, 1.6, 3.4, 5.5, 8.0, 10.8, 13.9, 17.2, 20.8, 24.5, 28.5, 32.7]
        var b = 0
        for l in limits where ms >= l { b += 1 }
        return b
    }

    /// Windrichting in acht streken: "ZW". Bij (bijna) windstil geen richting.
    static func compass(_ deg: Double) -> String {
        let names = ["N", "NO", "O", "ZO", "Z", "ZW", "W", "NW"]
        let i = Int(((deg.truncatingRemainder(dividingBy: 360) + 360 + 22.5) / 45).rounded(.down)) % 8
        return L(names[i])
    }

    /// Richting voluit, nog te vertalen met L(): "zuidwesten".
    static func richtingVoluit(_ deg: Double) -> String {
        let names = ["noorden", "noordoosten", "oosten", "zuidoosten", "zuiden", "zuidwesten", "westen", "noordwesten"]
        return names[Int(((deg.truncatingRemainder(dividingBy: 360) + 360 + 22.5) / 45).rounded(.down)) % 8]
    }

    /// Groot in de details: "ZW 4 Bft ↗" (zonder stoten).
    static func headline(_ h: Hour) -> String {
        bft(h.speed) == 0 ? L("windstil") : L("{0} {1} Bft", compass(h.from), bft(h.speed)) + " " + arrow(h.from)
    }

    /// Pijl die laat zien waar de wind heen waait (zoals op een weerkaart): wind uit het zuidwesten = ↗.
    static func arrow(_ from: Double) -> String {
        let arrows = ["\u{2193}", "\u{2199}", "\u{2190}", "\u{2196}", "\u{2191}", "\u{2197}", "\u{2192}", "\u{2198}"]
        let i = Int(((from.truncatingRemainder(dividingBy: 360) + 360 + 22.5) / 45).rounded(.down)) % 8
        return arrows[i]
    }

    /// Stoten noemen we pas als ze minstens 2 Beaufort boven de gemiddelde wind liggen.
    static func gustsWorthMentioning(_ h: Hour) -> Bool {
        bft(h.gust) >= bft(h.speed) + 2
    }

    /// Kort, voor de regel onder hoog- en laagwater: "ZW 4 Bft ↗" of "ZW 4 Bft ↗, stoten 6".
    static func short(_ h: Hour, arrow withArrow: Bool = true) -> String {
        let b = bft(h.speed)
        if b == 0 { return L("windstil") }
        var s = L("{0} {1} Bft", compass(h.from), b)
        if withArrow { s += " " + arrow(h.from) }
        if gustsWorthMentioning(h) { s += ", " + L("stoten {0}", bft(h.gust)) }
        return s
    }

    /// Voorgelezen tekst (VoiceOver): "Wind zuidwest 4 Beaufort, stoten 6".
    static func spoken(_ h: Hour) -> String {
        let b = bft(h.speed)
        if b == 0 { return L("Windstil") }
        var s = L("Wind {0} {1} Beaufort", compass(h.from), b)
        if gustsWorthMentioning(h) { s += ", " + L("stoten {0}", bft(h.gust)) }
        return s
    }

    /// "6 m/s (22 km/u)"
    static func speed(_ ms: Double) -> String {
        L("{0} m/s ({1} km/u)", Int(ms.rounded()), Int((ms * 3.6).rounded()))
    }

    /// Verwachting om de 3 uur voor de komende 12 uur, na de huidige waarde.
    static func outlook(_ info: Info) -> [Hour] {
        let start = info.now.t
        var out: [Hour] = []
        var next = start + 3 * 3600
        for h in info.hours where h.t >= next - 1800 && h.t <= start + 12 * 3600 + 1800 {
            out.append(h)
            next = h.t + 3 * 3600
        }
        return out
    }

    /// Hoogste stoot in de komende 12 uur, met tijdstip.
    static func maxGust(_ info: Info) -> Hour? {
        info.hours.filter { $0.t > info.now.t && $0.t <= info.now.t + 12 * 3600 }.max { $0.gust < $1.gust }
    }
}
