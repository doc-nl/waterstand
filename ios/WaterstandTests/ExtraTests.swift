import XCTest
@testable import WaterstandCore

/// Watertemperatuur en rivierafvoer.
final class ExtraTests: XCTestCase {
    override func tearDown() {
        StubProtocol.uninstall()
        super.tearDown()
    }

    func testParsePicksNewestSeriesAndSkipsMissing() {
        let t = 1796211600
        let data = T.rwsJSON([
            [(t - 1800, 6.0), (t - 1200, 6.1)],                      // reeks die eerder stopt
            [(t - 600, 7.0), (t, 999_999_999), (t - 1200, 6.8)],     // nieuwste, ongesorteerd
        ])
        let s = Extra.parse(data)
        XCTAssertEqual(s.map(\.0), [t - 1200, t - 600])  // 999999999 overgeslagen, gesorteerd
        XCTAssertEqual(s.map(\.1), [6.8, 7.0])
        XCTAssertTrue(Extra.parse(Data("geen json".utf8)).isEmpty)
    }

    func testTemp() throws {
        let now = 1796211600
        let place = Extra.tempStations[0]
        var s: [(Int, Double)] = stride(from: now - 26 * 3600, through: now - 600, by: 600).map { ($0, 6.0) }
        s[s.count - 1].1 = 6.5
        let t = try XCTUnwrap(Extra.temp(s, place: place, km: 2, now: now))
        XCTAssertEqual(t.value, 6.5)
        XCTAssertEqual(t.change24h ?? .nan, 0.5, accuracy: 1e-9)
        // Alleen de laatste 10 uur: geen verschil over 24 uur
        let kort = Array(s.suffix(60))
        XCTAssertNil(try XCTUnwrap(Extra.temp(kort, place: place, km: 2, now: now)).change24h)
        // Laatste meting ouder dan 3 uur: niet tonen
        XCTAssertNil(Extra.temp(s, place: place, km: 2, now: now + 4 * 3600))
        XCTAssertNil(Extra.temp([], place: place, km: 2, now: now))
    }

    func testFlow() throws {
        let now = 1796211600
        let river = Extra.rivers[0]
        let meting = [(now - 1200, 1100.0), (now - 600, 1110.0)]
        let fc = stride(from: now, through: now + 48 * 3600, by: 3600).map { ($0, 1100.0 + Double($0 - now) / 3600) }
        let f = try XCTUnwrap(Extra.flow(river, meting: meting, forecast: fc, now: now))
        XCTAssertEqual(f.value, 1110)
        XCTAssertEqual(f.in24h, 1124)
        XCTAssertEqual(f.peak, 1148)
        XCTAssertEqual(f.peakTime, now + 48 * 3600)
        let geen = try XCTUnwrap(Extra.flow(river, meting: meting, forecast: [], now: now))
        XCTAssertNil(geen.in24h)
        XCTAssertNil(geen.peak)
        XCTAssertNil(Extra.flow(river, meting: meting, forecast: fc, now: now + 7 * 3600))  // te oud
    }

    func testFormatting() {
        XCTAssertEqual(Extra.celsius(6.24), "6,2 °C")
        XCTAssertEqual(Extra.celsius(-1.5), "\u{2212}1,5 °C")
        XCTAssertEqual(Extra.flow(1110.4), "1.110 m³/s")
        XCTAssertEqual(Extra.flow(129), "129 m³/s")
        XCTAssertEqual(Extra.arrow(100, 110), "\u{2197}")
        XCTAssertEqual(Extra.arrow(100, 90), "\u{2198}")
        XCTAssertEqual(Extra.arrow(100, 103), "\u{2192}")
        XCTAssertEqual(Extra.arrow(100, nil), "")
    }

    func testTempPlaces() {
        let p = Extra.tempPlaces(51.98, 4.12)  // Hoek van Holland
        XCTAssertFalse(p.isEmpty)
        XCTAssertEqual(p.map(\.1), p.map(\.1).sorted())
        XCTAssertTrue(p.allSatisfy { $0.1 <= Extra.maxTempKm })
        XCTAssertTrue(Extra.tempPlaces(0, 0).isEmpty)  // ver weg: niets
    }

    /// Alles tegelijk: vijf verzoeken van 300 ms zijn samen ruim onder 1,5 s klaar.
    func testFetchRunsInParallel() async throws {
        let now = 1796211600
        StubProtocol.install { _, body in
            guard let (from, to) = body.periode else { return .init(status: 400) }
            let v = body.grootheid == "T" ? 7.0 : 1110.0
            let end = min(to, body.procesType == "meting" ? now - 600 : to)
            let pts = stride(from: (from + 599) / 600 * 600, through: end, by: 600).map { ($0, v) }
            return .init(body: T.rwsJSON([pts]), delay: 0.3)
        }
        let start = Date()
        let info = await Extra.fetch(lat: 51.98, lon: 4.12, now: now)
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertEqual(info.temp?.value, 7)
        XCTAssertEqual(info.flows.count, 2)
        XCTAssertEqual(info.flows.first?.value, 1110)
        XCTAssertEqual(StubProtocol.requests.count, 5)
        XCTAssertGreaterThanOrEqual(StubProtocol.maxRunning, 3)
        XCTAssertLessThan(elapsed, 0.9, "verzoeken lopen niet tegelijk")
    }

    func testFetchSurvivesErrors() async {
        StubProtocol.install { _, _ in .init(status: 503) }
        let info = await Extra.fetch(lat: 51.98, lon: 4.12, now: 1796211600)
        XCTAssertNil(info.temp)
        XCTAssertTrue(info.flows.isEmpty)
    }
}
