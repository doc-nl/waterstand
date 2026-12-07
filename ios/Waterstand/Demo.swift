import Foundation

/// Demostand voor schermafdrukken (App Store). Alleen aan met startargumenten, bijvoorbeeld:
///
///     xcrun simctl launch booted io.github.docnl.waterstand -demo 2026-11-26T09:41:00+01:00
///
/// - `-demo <ISO-tijd>`: de klok van de app staat stil op dit tijdstip. De gegevens komen gewoon
///   van Rijkswaterstaat; die bewaart ook oude verwachtingen, dus de grafiek is echt.
/// - `-demoScherm maan|instellingen|meetpunt|extra`: opent dat scherm zodra de gegevens er zijn.
/// - `-demoCursor <uren>`: zet de cursorlijn zoveel uur na nu (negatief = verleden).
/// - Instellingen kunnen ook als startargument, bijvoorbeeld `-back2 24 -ahead2 24 -warn 100 -night 1`.
///
/// Zonder `-demo` verandert er niets. Zie ios/tools/screenshots.sh.
enum Demo {
    private static let defaults = UserDefaults.standard

    /// Vaste tijd van de demostand, of nil als die uit staat.
    static let fixed: Date? = {
        guard let s = defaults.string(forKey: "demo"), !s.isEmpty else { return nil }
        let f = ISO8601DateFormatter()
        if let d = f.date(from: s) { return d }
        f.formatOptions.insert(.withFractionalSeconds)  // ook 2026-11-26T09:41:00.000+01:00
        return f.date(from: s)
    }()

    static var active: Bool { fixed != nil }

    /// Nu: de vaste demotijd, anders de echte klok.
    static var now: Date { fixed ?? Date() }
    static var nowS: Int { Int(now.timeIntervalSince1970) }

    static let screen = defaults.string(forKey: "demoScherm") ?? ""

    static let cursor: Double? = {
        guard let s = defaults.string(forKey: "demoCursor") else { return nil }
        return Double(s.replacingOccurrences(of: ",", with: "."))
    }()

    /// Geheel getal uit de instellingen; werkt ook voor een startargument (dat komt als tekst binnen).
    static func int(_ key: String) -> Int? {
        if let i = defaults.object(forKey: key) as? Int { return i }
        if let s = defaults.string(forKey: key) { return Int(s) }
        return nil
    }
}
