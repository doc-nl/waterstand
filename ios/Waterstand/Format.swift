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

    /// "02:20" als `t` vandaag is, anders met de weekdag ervoor: "za 02:20" (hoog- en laagwater van morgen).
    static func tideClock(_ t: Int, now: Int) -> String {
        let cal = Calendar.current
        let same = cal.isDate(Date(timeIntervalSince1970: TimeInterval(t)), inSameDayAs: Date(timeIntervalSince1970: TimeInterval(now)))
        return same ? clock(t) : "\(weekday(t)) \(clock(t))"
    }

    /// Afstand met het decimaalteken van de taal: "1,5" (of "1.5") of "22".
    static func km(_ km: Double) -> String {
        Taal.decimaal(km, km < 10 ? "%.1f" : "%.0f")
    }

    static var days: [String] {
        Taal.huidig == .en ? ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            : ["zo", "ma", "di", "wo", "do", "vr", "za"]
    }

    /// "za" voor een tijdstip (weekdag in de eigen tijdzone).
    static func weekday(_ t: Int) -> String {
        let wd = Calendar.current.component(.weekday, from: Date(timeIntervalSince1970: TimeInterval(t)))
        return days[(wd - 1) % 7]
    }

    static var months: [String] {
        Taal.huidig == .en ? ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
            : ["jan", "feb", "mrt", "apr", "mei", "jun", "jul", "aug", "sep", "okt", "nov", "dec"]
    }

    /// "vr 18 dec 01:30": weekdag, datum en tijd in de eigen tijdzone.
    static func dateClock(_ t: Int) -> String {
        let c = Calendar.current.dateComponents([.day, .month], from: Date(timeIntervalSince1970: TimeInterval(t)))
        return "\(weekday(t)) \(c.day ?? 1) \(months[((c.month ?? 1) - 1) % 12]) \(clock(t))"
    }

    /// Melding bij oude data: datum en tijd van de meting en hoe oud, in minuten, uren of dagen.
    static func staleData(_ t: Int, ageMin: Int) -> String {
        if ageMin >= 48 * 60 { return L("Data van {0} · {1} dagen oud", dateClock(t), ageMin / 1440) }
        if ageMin >= 120 { return L("Data van {0} · {1} uur oud", dateClock(t), ageMin / 60) }
        return L("Data van {0} · {1} min oud", dateClock(t), ageMin)
    }

    /// "−12 uur", "+1,5 dag", "+2 dagen", "nu": tijd ten opzichte van nu voor de randen.
    static func reach(_ hours: Double) -> String {
        let h = Int(hours.rounded())
        if h == 0 { return L("nu") }
        let sign = h < 0 ? minus : "+"
        if abs(h) < 24 { return sign + L("{0} uur", abs(h)) }
        let tenths = Int((hours * 10 / 24).rounded())  // dagen in tienden
        let a = abs(tenths)
        if a % 10 == 0 { return sign + (a == 10 ? L("1 dag") : L("{0} dagen", a / 10)) }
        return sign + L("{0} dag", "\(a / 10)\(Taal.huidig.komma)\(a % 10)")
    }
}
