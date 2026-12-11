import Foundation

/// Op- en ondergang van zon en maan, en de naam van de maanfase. Zelfde benaderingen als
/// src/astro.cpp van de firmware (ongeveer een minuut voor de zon, een paar minuten voor de maan).
enum Astro {
    private static let rad = Double.pi / 180

    /// Tijden in epoch-seconden; 0 als het die dag niet gebeurt.
    struct RiseSet {
        var rise = 0, set = 0
    }

    private static func days2000(_ t: Int) -> Double {
        Double(t) / 86400 + 2440587.5 - 2451545.0
    }

    private static func fromEcliptic(_ lambda: Double, _ beta: Double, _ d: Double) -> (ra: Double, dec: Double) {
        let eps = (23.439 - 0.0000004 * d) * rad
        let l = lambda * rad, b = beta * rad
        let ra = atan2(sin(l) * cos(eps) - tan(b) * sin(eps), cos(l))
        let dec = asin(sin(b) * cos(eps) + cos(b) * sin(eps) * sin(l))
        return (ra / rad, dec / rad)
    }

    private static func s(_ deg: Double) -> Double { sin(deg * rad) }
    private static func c(_ deg: Double) -> Double { cos(deg * rad) }

    /// Hoogte boven de horizon min de drempel h0 (graden). Zonder `horizon` is h0 de gewone op- en
    /// ondergang (rand van de schijf, met straalbreking); met `horizon` die hoogte, bijvoorbeeld −6.
    private static func altitude(_ moon: Bool, _ t: Int, _ lat: Double, _ lon: Double,
                                 horizon: Double? = nil) -> Double {
        let d = days2000(t)
        let h0: Double
        let p: (ra: Double, dec: Double)
        if moon {
            let T = d / 36525
            var lambda = 218.32 + 481267.881 * T + 6.29 * s(135.0 + 477198.87 * T)
            lambda += -1.27 * s(259.3 - 413335.36 * T) + 0.66 * s(235.7 + 890534.22 * T)
            lambda += 0.21 * s(269.9 + 954397.74 * T) - 0.19 * s(357.5 + 35999.05 * T)
            lambda += -0.11 * s(186.5 + 966404.03 * T)
            var beta = 5.13 * s(93.3 + 483202.02 * T) + 0.28 * s(228.2 + 960400.89 * T)
            beta += -0.28 * s(318.3 + 6003.15 * T) - 0.17 * s(217.6 - 407332.21 * T)
            var par = 0.9508 + 0.0518 * c(135.0 + 477198.87 * T) + 0.0095 * c(259.3 - 413335.36 * T)
            par += 0.0078 * c(235.7 + 890534.22 * T) + 0.0028 * c(269.9 + 954397.74 * T)
            p = fromEcliptic(lambda, beta, d)
            h0 = 0.7275 * par - 0.5667
        } else {
            let g = (357.529 + 0.98560028 * d) * rad
            let q = 280.459 + 0.98564736 * d
            p = fromEcliptic(q + 1.915 * sin(g) + 0.020 * sin(2 * g), 0, d)
            h0 = -0.833
        }
        let gmst = 280.46061837 + 360.98564736629 * d
        let H = (gmst + lon - p.ra) * rad
        let alt = asin(sin(lat * rad) * sin(p.dec * rad) + cos(lat * rad) * cos(p.dec * rad) * cos(H))
        return alt / rad - (horizon ?? h0)
    }

    private static func scan(_ moon: Bool, _ day: Int, _ lat: Double, _ lon: Double,
                             horizon: Double? = nil) -> RiseSet {
        let cal = Calendar.current
        let startDate = cal.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(day)))
        let endDate = cal.date(byAdding: .day, value: 1, to: startDate) ?? startDate.addingTimeInterval(86400)
        let start = Int(startDate.timeIntervalSince1970), end = Int(endDate.timeIntervalSince1970)

        var r = RiseSet()
        let step = 600
        var prev = altitude(moon, start, lat, lon, horizon: horizon)
        var t = start + step
        while t <= end {
            let cur = altitude(moon, t, lat, lon, horizon: horizon)
            if (prev < 0) != (cur < 0) {
                let at = t - step + Int(Double(step) * prev / (prev - cur))
                if prev < 0 && r.rise == 0 { r.rise = at }
                if prev >= 0 && r.set == 0 { r.set = at }
            }
            prev = cur
            t += step
        }
        return r
    }

    static func sun(_ day: Int, _ lat: Double, _ lon: Double) -> RiseSet { scan(false, day, lat, lon) }

    /// Schemering: `rise` is het begin 's ochtends, `set` het eind 's avonds; de zon staat dan
    /// `depth` graden onder de horizon (6 = burgerlijk, 12 = nautisch). 0 als het die dag niet
    /// zo donker wordt (nautisch rond midzomer verder naar het noorden).
    static func twilight(_ day: Int, _ lat: Double, _ lon: Double, depth: Double) -> RiseSet {
        scan(false, day, lat, lon, horizon: -depth)
    }

    static func moon(_ day: Int, _ lat: Double, _ lon: Double) -> RiseSet { scan(true, day, lat, lon) }

    static func phaseName(_ p: Double) -> String {
        let day = 1.5 / 29.53
        if p < day || p > 1 - day { return L("Nieuwe maan") }
        if abs(p - 0.25) < day { return L("Eerste kwartier") }
        if abs(p - 0.5) < day { return L("Volle maan") }
        if abs(p - 0.75) < day { return L("Laatste kwartier") }
        if p < 0.25 { return L("Wassende sikkel") }
        if p < 0.5 { return L("Wassende maan") }
        if p < 0.75 { return L("Afnemende maan") }
        return L("Afnemende sikkel")
    }
}
