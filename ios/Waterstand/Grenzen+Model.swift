/// Grenzen van Rijkswaterstaat per meetpunt (de lijst staat in Grenzen.swift, gegenereerd).
enum Grenzen {
    /// Geen grens voor deze klasse.
    static let geen = Int.min

    /// Ondergrens: daaronder "Verlaagde waterstand".
    struct Levels {
        var low: Int?
        /// Licht verhoogd, verhoogd, hoogwater, extreem (nil = geen).
        var upper: [Int?]
    }

    static func levels(_ code: String?) -> Levels? {
        guard let code, let g = all[code], g.count == 5 else { return nil }
        func v(_ i: Int) -> Int? { g[i] == geen ? nil : g[i] }
        return Levels(low: v(0), upper: [v(1), v(2), v(3), v(4)])
    }
}
