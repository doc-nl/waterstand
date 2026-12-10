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

    func testSpringNeapAndRange() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let now = T.time("2026-12-06T23:00:00Z")
        let starts = GetijMaand.dayStarts(now: now, calendar: cal)
        XCTAssertEqual(starts.count, GetijMaand.daysBack + GetijMaand.daysAhead + 1)
        let t0 = starts[0] - 7 * 3600
        let count = (starts.last! + 7 * 3600 - t0) / GetijMaand.slot + 1
        let springAt = starts[GetijMaand.daysBack + 9] + 12 * 3600  // midden op dag 9 na vandaag
        let values = synthetic(t0: t0, count: count, springAt: springAt)
        guard let g = GetijMaand.compute(code: "x", t0: t0, values: values, dayStarts: starts,
                                         today: GetijMaand.daysBack) else { return XCTFail("geen info") }
        XCTAssertEqual(g.spring, GetijMaand.daysBack + 9)
        // Doodtij ruim 7 dagen eerder of later: eerder valt vóór vandaag, dus later (dag 16 of 17)
        XCTAssertNotNil(g.neap)
        XCTAssertTrue([GetijMaand.daysBack + 1, GetijMaand.daysBack + 2, GetijMaand.daysBack + 16,
                       GetijMaand.daysBack + 17].contains(g.neap!), "doodtij op \(g.neap!)")
        XCTAssertTrue(g.tidal)
        XCTAssertEqual(Double(g.mean), 100, accuracy: 8)
        XCTAssertEqual(Double(g.ranges[g.spring!]!), 140, accuracy: 6)
    }

    func testGapsAndFlatWater() {
        let now = T.time("2026-12-06T23:00:00Z")
        let starts = GetijMaand.dayStarts(now: now)
        let t0 = starts[0] - 7 * 3600
        let count = (starts.last! + 7 * 3600 - t0) / GetijMaand.slot + 1
        let flat = [Int](repeating: 3, count: count)
        let g = GetijMaand.compute(code: "x", t0: t0, values: flat, dayStarts: starts, today: GetijMaand.daysBack)
        XCTAssertEqual(g?.mean, 0)
        XCTAssertEqual(g?.tidal, false)
        let empty = [Int](repeating: WaterData.noValue, count: count)
        XCTAssertNil(GetijMaand.compute(code: "x", t0: t0, values: empty, dayStarts: starts, today: GetijMaand.daysBack))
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
}
