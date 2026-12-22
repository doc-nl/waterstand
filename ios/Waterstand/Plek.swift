import Foundation

/// Laatst bekende plek van de telefoon, zodat de app meteen het goede meetpunt toont. Staat in een eigen
/// bestand dat niet meegaat in de reservekopie (iCloud of computer); gewone instellingen gaan wel mee.
enum Plek {
    private struct Inhoud: Codable {
        let lat: Double, lon: Double
    }

    private static var url: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("plek.plist")
    }

    /// De bewaarde plek, of nil. Tot en met 4.1 stond hij bij de instellingen: die verhuist hier.
    static func laad(_ defaults: UserDefaults = .standard) -> (lat: Double, lon: Double)? {
        if defaults.object(forKey: "lat") != nil {
            let lat = defaults.double(forKey: "lat"), lon = defaults.double(forKey: "lon")
            if lees() == nil { bewaar(lat: lat, lon: lon) }
            defaults.removeObject(forKey: "lat")
            defaults.removeObject(forKey: "lon")
            return lees() ?? (lat, lon)
        }
        return lees()
    }

    static func bewaar(lat: Double, lon: Double) {
        guard var u = url, let data = try? PropertyListEncoder().encode(Inhoud(lat: lat, lon: lon)) else { return }
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? data.write(to: u, options: .atomic)) != nil else { return }
        // Atomair schrijven maakt een nieuw bestand, dus dit elke keer opnieuw zetten
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
    }

    private static func lees() -> (lat: Double, lon: Double)? {
        guard let u = url, let data = try? Data(contentsOf: u),
              let p = try? PropertyListDecoder().decode(Inhoud.self, from: data) else { return nil }
        return (p.lat, p.lon)
    }
}
