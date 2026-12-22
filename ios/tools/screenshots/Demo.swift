import Foundation

/// Demostand voor de schermafdrukken in de App Store. Dit bestand hoort NIET bij de app: screenshots.sh
/// zet het samen met demo.patch in een tijdelijke kopie van de broncode. Startargumenten:
///
/// - `-demo <ISO-tijd>`: de klok van de app staat stil op dit tijdstip. De gegevens komen gewoon van
///   Rijkswaterstaat (die bewaart oude metingen en verwachtingen) en Open-Meteo, dus de grafiek is echt.
/// - `-demoScherm kalender|widgets|maan|kaart|meetpunt|instellingen|extra`: opent dat scherm.
/// - `-demoCursor <uren>`: zet de cursorlijn zoveel uur na nu (negatief = verleden).
/// - Instellingen kunnen ook, bijvoorbeeld `-back2 24 -ahead2 24 -warn 100 -night 1 -alat YES -taal en`.
enum Demo {
    private static var defaults: UserDefaults { .standard }

    static let fixed: Date? = {
        guard let s = defaults.string(forKey: "demo"), !s.isEmpty else { return nil }
        return ISO8601DateFormatter().date(from: s)
    }()

    static var active: Bool { fixed != nil }
    static var now: Date { fixed ?? Date() }
    static var nowS: Int { Int(now.timeIntervalSince1970) }

    static let screen = UserDefaults.standard.string(forKey: "demoScherm") ?? ""
    static let cursor: Double? = UserDefaults.standard.string(forKey: "demoCursor").flatMap { Double($0) }

    /// Geheel getal uit de instellingen; een startargument komt als tekst binnen.
    static func int(_ key: String) -> Int? {
        if let i = defaults.object(forKey: key) as? Int { return i }
        return defaults.string(forKey: key).flatMap { Int($0) }
    }

    /// De wind op het demotijdstip, uit het archief van Open-Meteo in plaats van de wind van vandaag.
    static func wind(lat: Double, lon: Double) async -> Wind.Info? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        let vars = "wind_speed_10m,wind_direction_10m,wind_gusts_10m"
        let url = "https://historical-forecast-api.open-meteo.com/v1/forecast?latitude=\(String(format: "%.2f", lat))"
            + "&longitude=\(String(format: "%.2f", lon))&start_date=\(f.string(from: now))"
            + "&end_date=\(f.string(from: now.addingTimeInterval(86400)))&hourly=\(vars)&wind_speed_unit=ms&timeformat=unixtime"
        guard let u = URL(string: url), let (data, _) = try? await Rws.session.data(from: u),
              var doc = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let h = doc["hourly"] as? [String: Any], let time = h["time"] as? [NSNumber],
              let i = time.indices.min(by: { abs(time[$0].intValue - nowS) < abs(time[$1].intValue - nowS) })
        else { return nil }
        // Zelfde vorm als het antwoord dat de app normaal krijgt: "current" plus de uren vanaf nu
        var cur: [String: Any] = ["time": nowS]
        var uren: [String: Any] = ["time": Array(time[i...])]
        for v in vars.split(separator: ",").map(String.init) {
            guard let a = h[v] as? [Any] else { return nil }
            cur[v] = a[i]
            uren[v] = Array(a[i...])
        }
        doc["current"] = cur
        doc["hourly"] = uren
        return (try? JSONSerialization.data(withJSONObject: doc)).flatMap { Wind.parse($0) }
    }
}
