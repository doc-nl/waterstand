import SwiftUI

/// Hoe een lijn getekend wordt. Elke reeks heeft naast een eigen kleur ook een eigen patroon, zodat
/// de lijnen zonder kleur te onderscheiden zijn (WCAG 1.4.1): gemeten doorgetrokken, verwacht in
/// lange strepen, astronomisch in korte streepjes.
enum Lijn {
    case vol, strepen, stippels

    /// Streeppatroon van de verwachting. De ronde uiteinden maken elke streep een lijndikte langer.
    static let verwacht: [CGFloat] = [10, 7]
    /// Hetzelfde patroon voor de kleinere grafiek in de widgets.
    static let verwachtKlein: [CGFloat] = [6, 4.5]
}

/// Kleuren van het ontwerp van het ronde scherm (zie ui.cpp van de firmware en Theme.java van Android).
/// Tekst haalt minstens 4,5:1 op bg, panel en btn, lijnen en vlakjes met betekenis minstens 3:1.
/// `grid` is alleen versiering (de getallen staan ernaast).
enum Theme {
    static let bg = Color(hex: 0x061018), text = Color(hex: 0xEAF2F6), stn = Color(hex: 0x9FB2C0)
    static let dim = Color(hex: 0x8599A8), leg = Color(hex: 0xC8D6DF)
    static let warn = Color(hex: 0xF6C04F), err = Color(hex: 0xFF7A6B), up = Color(hex: 0x5EE0A0), down = Color(hex: 0x7CC8FF)
    static let meas = Color(hex: 0x38BDF8), fcst = Color(hex: 0xFF7A59), astro = Color(hex: 0x8A9AA8)
    static let grid = Color(hex: 0x162A38), zero = Color(hex: 0x547086), btn = Color(hex: 0x13293A)
    static let panel = Color(hex: 0x0C1C28)
    static let gear = Color(hex: 0x8FA6B6), moonLit = Color(hex: 0xF2E8C9), moonDark = Color(hex: 0x22313B)

    /// Klassen van Rijkswaterstaat: licht verhoogd, verhoogd, hoogwater, extreem.
    static var classNames: [String] { [L("Licht verhoogd"), L("Verhoogde waterstand"), L("Hoogwater"), L("Extreem hoogwater")] }
    /// Verlaagde waterstand (onder de ondergrens). Paars: niet te verwarren met de blauwe meting.
    static let low = Color(hex: 0xC084FC)
    static let classColors = [Color(hex: 0xF6C04F), Color(hex: 0xFF9F43), Color(hex: 0xFF7A6B), Color(hex: 0xFF5A5A)]
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}
