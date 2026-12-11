import Foundation

/// Opmaak van getallen en tijden zoals op het scherm van de firmware.
enum Format {
    static let minus = "\u{2212}"  // echt minteken
    static let dot = "\u{00B7}"

    /// "+12", "−5" of "0".
    static func signed(_ v: Int) -> String {
        if v > 0 { return "+\(v)" }
        if v < 0 { return minus + String(-v) }
        return "0"
    }

    static func clock(_ t: Int) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: TimeInterval(t)))
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// Afstand met decimale komma: "1,5" of "22".
    static func km(_ km: Double) -> String {
        String(format: km < 10 ? "%.1f" : "%.0f", km).replacingOccurrences(of: ".", with: ",")
    }

    static let days = ["zo", "ma", "di", "wo", "do", "vr", "za"]

    /// "za" voor een tijdstip (weekdag in de eigen tijdzone).
    static func weekday(_ t: Int) -> String {
        let wd = Calendar.current.component(.weekday, from: Date(timeIntervalSince1970: TimeInterval(t)))
        return days[(wd - 1) % 7]
    }

    /// "−12 uur", "+1,5 dag", "+2 dagen", "nu": tijd ten opzichte van nu voor de randen.
    static func reach(_ hours: Double) -> String {
        let h = Int(hours.rounded())
        if h == 0 { return "nu" }
        let sign = h < 0 ? minus : "+"
        if abs(h) < 24 { return "\(sign)\(abs(h)) uur" }
        let tenths = Int((hours * 10 / 24).rounded())  // dagen in tienden
        let a = abs(tenths)
        if a % 10 == 0 { return "\(sign)\(a / 10) \(a == 10 ? "dag" : "dagen")" }
        return "\(sign)\(a / 10),\(a % 10) dag"
    }
}
