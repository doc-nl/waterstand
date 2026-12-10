import XCTest
@testable import WaterstandCore

/// Rekenmodel van de vaarplanner: interpolatie, wind, vaartijd met en tegen de stroom,
/// beoordeling en de keuze van het beste vertrek.
final class VaarplannerTests: XCTestCase {
    typealias V = Vaarplanner

    private let t0 = 1796211600

    /// Constante stroom (m/s, + = eb) op alle drie de trajecten, 3 dagen lang.
    private func input(current: Double, level: Double? = nil) -> V.Input {
        var d = V.Input()
        var s = V.Series()
        for t in stride(from: t0 - 3600, through: t0 + 3 * 86400, by: 600) {
            s.t.append(t)
            s.v.append(current)
        }
        for c in V.stationCodes { d.current[c] = s }
        if let level {
            d.level = V.Series(t: s.t, v: s.t.map { _ in level })
        }
        return d
    }

    func testSeriesInterpolation() {
        let s = V.Series(t: [0, 600, 1200], v: [0, 1, 3])
        XCTAssertEqual(s.value(at: 300), 0.5)
        XCTAssertEqual(s.value(at: 600), 1)
        XCTAssertEqual(s.value(at: 900), 2)
        XCTAssertNil(s.value(at: -1))
        XCTAssertNil(s.value(at: 1201))
        XCTAssertNil(V.Series().value(at: 0))
        XCTAssertEqual(V.Series(t: [5, 5], v: [2, 2]).value(at: 5), 2)
    }

    func testEbbSign() {
        XCTAssertEqual(V.Series(t: [0, 1, 2], v: [0.5, 0.4, -0.3]).ebbSign(default: -1), 1)
        XCTAssertEqual(V.Series(t: [0, 1, 2], v: [-0.5, -0.4, 0.3]).ebbSign(default: 1), -1)
        XCTAssertEqual(V.Series(t: [0, 1], v: [0, 0.01]).ebbSign(default: -1), -1)  // geen stroom: standaard
    }

    func testWindHelpers() {
        XCTAssertEqual(V.bft(0), 0)
        XCTAssertEqual(V.bft(5.0), 3)
        XCTAssertEqual(V.bft(8.0), 5)
        XCTAssertEqual(V.bft(40), 12)
        XCTAssertEqual(V.compass(0), "N")
        XCTAssertEqual(V.compass(45), "NO")
        XCTAssertEqual(V.compass(350), "N")
        XCTAssertEqual(V.compass(225), "ZW")
        XCTAssertEqual(V.compass(-90), "W")
        XCTAssertEqual(V.angleDiff(350, 10), 20)
        XCTAssertEqual(V.angleDiff(90, 270), 180)
        let w = V.Wind(t: [t0, t0 + 3600], speed: [3, 9], gust: [5, 12], dirFrom: [180, 200])
        XCTAssertEqual(w.at(t0 + 1000)?.speed, 3)
        XCTAssertEqual(w.at(t0 + 2000)?.speed, 9)
        XCTAssertNil(w.at(t0 + 3 * 3600))
    }

    func testTripWithoutCurrent() throws {
        let tr = try XCTUnwrap(V.trip(input(current: 0), V.Settings(), .toKil, depart: t0))
        XCTAssertEqual(tr.minutes, Int((V.routeKm / 10 * 60).rounded()))  // 14 km bij 10 km/u = 84 min
        XCTAssertEqual(tr.legs.count, V.route.count)
        XCTAssertEqual(tr.legs.first?.segment.name, V.route.first?.name)
        XCTAssertEqual(tr.legs.last?.end, tr.arrive)
    }

    func testTripWithAndAgainstCurrent() throws {
        let data = input(current: 0.5)  // eb: mee naar de Kil, tegen terug
        let heen = try XCTUnwrap(V.trip(data, V.Settings(), .toKil, depart: t0))
        let terug = try XCTUnwrap(V.trip(data, V.Settings(), .toDordrecht, depart: t0))
        XCTAssertEqual(Double(heen.arrive - heen.depart), 14000 / (10 / 3.6 + 0.5), accuracy: 2)
        XCTAssertEqual(Double(terug.arrive - terug.depart), 14000 / (10 / 3.6 - 0.5), accuracy: 2)
        XCTAssertEqual(terug.legs.first?.segment.name, V.route.last?.name)  // omgekeerde volgorde
        XCTAssertTrue(heen.legs.allSatisfy { ($0.along ?? 0) > 0 })
        XCTAssertTrue(terug.legs.allSatisfy { ($0.along ?? 0) < 0 })
    }

    func testTooStrongCurrentIsPoor() throws {
        let trips = V.trips(input(current: 2.6), V.Settings(), .toDordrecht, from: t0)
        let tr = try XCTUnwrap(trips.first)
        XCTAssertTrue(tr.legs.contains { $0.tooStrong })
        XCTAssertEqual(tr.rating, .poor)
        XCTAssertTrue(tr.warnings.contains("Stroom tegen is sterker dan de boot vaart"))
    }

    func testTripNeedsForecast() {
        XCTAssertNil(V.trip(V.Input(), V.Settings(), .toKil, depart: t0))  // geen stroomgegevens
        XCTAssertNil(V.trip(input(current: 0), V.Settings(), .toKil, depart: t0 + 4 * 86400))  // buiten de reeks
    }

    func testBridgeClearance() throws {
        var s = V.Settings()
        s.boatHeight = 6
        let tr = try XCTUnwrap(V.trips(input(current: 0, level: 1.0), s, .toKil, from: t0).first)
        XCTAssertEqual(tr.bridgeClearance ?? 0, V.bridgeClearance + (s.refLevel - 1.0), accuracy: 1e-9)
        XCTAssertTrue(tr.warnings.contains { $0.hasPrefix("Prins Hendrikbrug") })
    }

    func testTripsHorizonAndBest() throws {
        let trips = V.trips(input(current: 0), V.Settings(), .toKil, from: t0 + 1)
        XCTAssertEqual(trips.first?.depart, t0 + 600)  // afgerond op 10 minuten
        XCTAssertTrue(zip(trips, trips.dropFirst()).allSatisfy { $1.depart - $0.depart == 600 })
        XCTAssertLessThanOrEqual(trips.last?.depart ?? .max, t0 + V.horizonHours * 3600)
        // Overal even snel en goed: het midden van het vlakke dal
        let best = try XCTUnwrap(V.best(trips, from: t0, to: t0 + 6 * 3600))
        XCTAssertGreaterThan(best.depart, t0 + 600)
        XCTAssertLessThan(best.depart, t0 + 6 * 3600)
        let late = try XCTUnwrap(V.latestDeparture(trips, arriveBy: t0 + 4 * 3600))
        XCTAssertLessThanOrEqual(late.arrive, t0 + 4 * 3600)
        XCTAssertGreaterThan(late.arrive, t0 + 4 * 3600 - 600)
        XCTAssertNil(V.best(trips, from: t0 - 7200, to: t0 - 3600))
    }
}
