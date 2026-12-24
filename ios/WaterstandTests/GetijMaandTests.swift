import XCTest
@testable import WaterstandCore

final class GetijMaandTests: XCTestCase {
    /// Kunstmatig getij: halfdaags (12 u 25 min) met een amplitude die in 14,77 dagen op en neer gaat.
    private func synthetic(t0: Int, count: Int, springAt: Int) -> [Int] {
        (0..<count).map { i in
            let t = Double(t0 + i * GetijMaand.slot)
            let amp = 50 + 20 * cos(2 * Double.pi * (t - Double(springAt)) / (14.765 * 86400))
            return Int((amp * cos(2 * Double.pi * t / (12.42 * 3600))).rounded())
        }
    }

    /// Dagen van de getijkalender rond `starts`, uit een reeks op 10 minuten (zoals voor Moerdijk vóór 2027).
    private func calendarDays(_ starts: [Int], cal: Calendar, values: (Int, Int) -> [Int]) -> [GetijKalender.Day] {
        let m = GetijKalender.marginDays
        let first = Date(timeIntervalSince1970: TimeInterval(starts[0]))
        let ext = (-m...(starts.count - 1 + m)).map { k in
            Int(cal.date(byAdding: .day, value: k, to: first)!.timeIntervalSince1970)
        }
        let t0 = ext[0] - 7 * 3600
        let count = (ext.last! + 7 * 3600 - t0) / GetijMaand.slot + 1
        let extremes = GetijKalender.detect(values(t0, count), t0: t0)
        return GetijKalender.build(year: 2026, month: 12, extremes: extremes, dayStarts: ext, calendar: cal).days
    }

    func testSpringNeapAndRange() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let now = T.time("2026-12-06T23:00:00Z")
        let starts = GetijMaand.dayStarts(now: now, calendar: cal)
        XCTAssertEqual(starts.count, GetijMaand.daysBack + GetijMaand.daysAhead + 1)
        // Springtij midden op dag 4 na vandaag (11 dec, twee dagen na nieuwe maan van 9 dec)
        let springAt = starts[GetijMaand.daysBack + 4] + 12 * 3600
        let days = calendarDays(starts, cal: cal) { t0, count in self.synthetic(t0: t0, count: count, springAt: springAt) }
        guard let g = GetijMaand.compute(code: "x", dayStarts: starts, today: GetijMaand.daysBack, days: days)
        else { return XCTFail("geen info") }
        // Grootste getijverschil vanaf nieuwe maan (9 dec) en de vier dagen erna
        XCTAssertEqual(g.spring, GetijMaand.daysBack + 4)
        // Kleinste getijverschil vanaf eerste kwartier (17 dec) en de vier dagen erna
        XCTAssertEqual(g.neap, GetijMaand.daysBack + 11)
        XCTAssertTrue(g.tidal)
        XCTAssertEqual(Double(g.mean), 100, accuracy: 8)
        XCTAssertEqual(Double(g.ranges[g.spring!]!), 140, accuracy: 6)
    }

    func testAggerCountsOnce() {
        // Een agger (twee laagwaters kort na elkaar) mag het getijverschil niet vergroten
        let day = 86400, start = T.time("2026-12-01T00:00:00Z")
        var ex: [GetijKalender.Extreme] = []
        var t = start - day
        while t < start + 2 * day {
            ex.append(GetijKalender.Extreme(t: t, cm: 100, high: true))
            ex.append(GetijKalender.Extreme(t: t + 5 * 3600, cm: -60, high: false))
            ex.append(GetijKalender.Extreme(t: t + 7 * 3600, cm: -55, high: false))
            t += 44700
        }
        // 100 − (−60) = 160, of 155 in een uur waarvan het venster alleen het tweede laagwater ziet
        let r = GetijKalender.dayRange(ex, from: start, to: start + day) ?? 0
        XCTAssertTrue(r >= 155 && r <= 160, "getijverschil \(r)")
    }

    func testFlatWater() {
        let now = T.time("2026-12-06T23:00:00Z")
        let starts = GetijMaand.dayStarts(now: now)
        // Vlak water heeft geen hoog- en laagwaters, dus geen getijverschil
        let flat = calendarDays(starts, cal: .current) { _, count in [Int](repeating: 3, count: count) }
        XCTAssertNil(GetijMaand.compute(code: "x", dayStarts: starts, today: GetijMaand.daysBack, days: flat))
        XCTAssertNil(GetijMaand.compute(code: "x", dayStarts: starts, today: GetijMaand.daysBack, days: []))
    }

    func testTwilightDordrecht() {
        // 6 december bij Dordrecht: burgerlijke schemering rond 07:55-17:10, nautisch rond 07:15-17:50
        let day = T.time("2026-12-06T11:00:00Z")
        let sun = Astro.sun(day, 51.81, 4.67)
        let civil = Astro.twilight(day, 51.81, 4.67, depth: 6)
        let naut = Astro.twilight(day, 51.81, 4.67, depth: 12)
        XCTAssertTrue(naut.rise < civil.rise && civil.rise < sun.rise)
        XCTAssertTrue(sun.set < civil.set && civil.set < naut.set)
        XCTAssertEqual(Double(sun.rise - civil.rise) / 60, 42, accuracy: 6)
        XCTAssertEqual(Double(civil.rise - naut.rise) / 60, 42, accuracy: 6)
    }

    /// Agger en lange eb: 6 uren zonder hoog- of laagwater binnen het venster, toch een getijverschil.
    func testRangeWithGaps() {
        let start = T.time("2027-08-03T22:00:00Z")
        let e = [-10, -3, 4, 11, 18, 25].map { uur in
            let hoog = [-3, 11, 25].contains(uur)
            return GetijKalender.Extreme(t: start + uur * 3600, cm: hoog ? 100 : -50, high: hoog)
        }
        XCTAssertEqual(GetijKalender.dayRange(e, from: start, to: start + 86400), 150)
        XCTAssertNil(GetijKalender.dayRange(Array(e.prefix(3)), from: start, to: start + 86400))
    }
}
