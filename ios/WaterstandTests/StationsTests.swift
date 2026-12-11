import XCTest
@testable import WaterstandCore

/// Meetpuntenlijst, grenzen, opmaak en zon en maan. Dezelfde gevallen als de firmware-tests.
final class StationsTests: XCTestCase {
    override func setUp() {
        super.setUp()
        NSTimeZone.default = TimeZone(identifier: "Europe/Amsterdam")!
    }

    func testNearest() {
        XCTAssertEqual(Stations.nearest(51.98, 4.12)?.code, "hoekvanholland")
        XCTAssertEqual(Stations.nearest(53.16, 5.41)?.code, "harlingen.waddenzee")
        XCTAssertEqual(Stations.nearest(51.44, 3.58)?.code, "vlissingen")
        XCTAssertEqual(Stations.nearest(51.8133, 4.6901)?.code, "dordrecht.oudemaas.benedenmerwede")
        // Nijkerk: Nuldernauw heeft alleen een meting, Nijkerkernauw ook een verwachting
        XCTAssertEqual(Stations.find("nijkerk.nuldernauw")?.full, false)
        XCTAssertEqual(Stations.nearest(52.2629, 5.4754)?.code, "nijkerk.nijkerkernauw")
    }

    func testNearestIncludeBare() throws {
        let aadorp = try XCTUnwrap(Stations.find("aadorp"))
        XCTAssertFalse(aadorp.full)
        let full = try XCTUnwrap(Stations.nearest(aadorp.lat, aadorp.lon))
        XCTAssertTrue(full.full)
        XCTAssertGreaterThan(Stations.distanceKm(aadorp.lat, aadorp.lon, full), 5)
        XCTAssertTrue(Stations.nearest(aadorp.lat, aadorp.lon, includeBare: true) === aadorp)
    }

    func testListIsConsistent() {
        XCTAssertGreaterThan(Stations.all.count, 300)
        XCTAssertEqual(Set(Stations.all.map(\.code)).count, Stations.all.count, "dubbele codes")
        for s in Stations.all {
            XCTAssertTrue(((50.5...56).contains(s.lat) && (2...7.5).contains(s.lon))  // Nederland en Noordzee
                          || ((11...19).contains(s.lat) && (-70 ... -62).contains(s.lon)), s.code)  // Caribisch NL
            XCTAssertFalse(s.naam.isEmpty)
        }
        XCTAssertNil(Stations.find("bestaatniet"))
        XCTAssertNil(Stations.find(nil))
        let list = Stations.byDistance(51.98, 4.12)
        XCTAssertEqual(list.first?.code, "hoekvanholland")
        let d = list.map { Stations.distanceKm(51.98, 4.12, $0) }
        XCTAssertEqual(d, d.sorted())
    }

    func testDistance() throws {
        let dd = try XCTUnwrap(Stations.find("dordrecht.oudemaas.benedenmerwede"))
        XCTAssertLessThan(Stations.distanceKm(51.8133, 4.6901, dd), 5)
        let hvh = try XCTUnwrap(Stations.find("hoekvanholland"))
        XCTAssertEqual(Stations.distanceKm(dd.lat, dd.lon, hvh), 43, accuracy: 3)
    }

    func testGrenzen() {
        XCTAssertNil(Grenzen.levels(nil))
        XCTAssertNil(Grenzen.levels("bestaatniet"))
        // Elke code met grenzen bestaat als meetpunt, en grenzen lopen op
        for (code, _) in Grenzen.all {
            XCTAssertNotNil(Stations.find(code), code)
            guard let g = Grenzen.levels(code) else { XCTFail(code); continue }
            let up = g.upper.compactMap { $0 }
            XCTAssertEqual(up, up.sorted(), code)
            if let low = g.low, let first = up.first { XCTAssertLessThan(low, first, code) }
        }
    }

    func testFormat() {
        XCTAssertEqual(Format.signed(12), "+12")
        XCTAssertEqual(Format.signed(-5), "\u{2212}5")
        XCTAssertEqual(Format.signed(0), "0")
        XCTAssertEqual(Format.km(1.46), "1,5")
        XCTAssertEqual(Format.km(22.4), "22")
        let t = T.time("2026-12-02T15:30:00Z")
        XCTAssertEqual(Format.clock(t), "16:30")
        XCTAssertEqual(Format.weekday(t), "wo")
    }

    func testAstro() {
        let t = T.time("2026-12-02T15:30:00Z")
        let sun = Astro.sun(t, 51.8133, 4.6901), moon = Astro.moon(t, 51.8133, 4.6901)
        // Ter vergelijking (getij-app, Dordrecht): zon 08:27-16:35, maan 01:04-13:32.
        XCTAssertTrue(["08:26", "08:27", "08:28"].contains(T.local(sun.rise)), T.local(sun.rise))
        XCTAssertTrue(T.local(sun.set).hasPrefix("16:3"), T.local(sun.set))
        XCTAssertTrue(T.local(moon.rise).hasPrefix("01:0"), T.local(moon.rise))
        XCTAssertTrue(T.local(moon.set).hasPrefix("13:3"), T.local(moon.set))
        XCTAssertEqual(Astro.phaseName(WaterData.moonPhase(t)), "Laatste kwartier")
    }
}
