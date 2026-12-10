import XCTest
@testable import WaterstandCore

/// De cache op schijf: alleen getallen, met controle op versie, leeftijd en vorm, en veilige
/// bestandsnamen.
final class CacheTests: XCTestCase {
    private func sample(_ now: Int) -> WaterData {
        let d = WaterData(now: now)
        for i in 0..<WaterData.gridSlots {
            if i <= WaterData.nowSlot { d.put(WaterData.meting, d.timeOf(i), Double(i % 50)) }
            d.put(WaterData.verwachting, d.timeOf(i), Double(i % 70) - 20)
        }
        d.valid = true
        d.fullFetchAt = now
        return d
    }

    func testFileNameRejectsPathTricks() {
        XCTAssertEqual(Cache.fileName("hoekvanholland"), "hoekvanholland.plist")
        XCTAssertEqual(Cache.fileName("dordrecht.oudemaas.benedenmerwede"), "dordrecht.oudemaas.benedenmerwede.plist")
        for bad in ["", "../etc/passwd", "a/b", ".verborgen", "a b", "x\u{0}y", "é", String(repeating: "a", count: 101)] {
            XCTAssertNil(Cache.fileName(bad), bad)
        }
    }

    /// Elk meetpunt uit de lijst moet een geldige bestandsnaam opleveren, anders werkt de cache
    /// daar stil niet.
    func testEveryStationHasCacheFileName() {
        for s in Stations.all { XCTAssertNotNil(Cache.fileName(s.code), s.code) }
    }

    func testSnapshotRoundTrip() throws {
        let now = 1796211600
        let d = sample(now)
        let s = Cache.snapshot(d, code: "hoekvanholland")
        // Via de echte codering (binair plist), zoals op schijf
        let enc = PropertyListEncoder()
        enc.outputFormat = .binary
        let back = try PropertyListDecoder().decode(Cache.Snapshot.self, from: enc.encode(s))
        let r = try XCTUnwrap(Cache.restore(back, now: now + 120))
        XCTAssertTrue(r.valid)
        XCTAssertEqual(r.fullFetchAt, now)
        XCTAssertEqual(r.lastMeasurement, d.lastMeasurement)
        XCTAssertEqual(r.lastMeasurementTime, d.lastMeasurementTime)
        XCTAssertEqual(r.values, d.values)  // binnen hetzelfde slot: alles op dezelfde plek
        // Een uur later: verschoven, waarden horen nog bij dezelfde tijd
        let r2 = try XCTUnwrap(Cache.restore(back, now: now + 3600))
        XCTAssertEqual(r2.values[WaterData.verwachting][0], d.values[WaterData.verwachting][6])
    }

    func testRestoreRejectsBadSnapshots() {
        let now = 1796211600
        let good = Cache.snapshot(sample(now), code: "x")
        XCTAssertNotNil(Cache.restore(good, now: now))
        XCTAssertNil(Cache.restore(good, now: now + Cache.maxAgeSeconds))  // te oud
        XCTAssertNil(Cache.restore(good, now: now - 3600))  // uit de toekomst
        var s = good
        s.version = 999
        XCTAssertNil(Cache.restore(s, now: now))
        s = good
        s.values.removeLast()
        XCTAssertNil(Cache.restore(s, now: now))
        s = good
        s.values[0].removeLast()
        XCTAssertNil(Cache.restore(s, now: now))
        s = good
        s.slotSeconds = 300
        XCTAssertNil(Cache.restore(s, now: now))
        s = good
        s.gridStart += 1
        XCTAssertNil(Cache.restore(s, now: now))
        s = good
        s.values = s.values.map { $0.map { _ in Int32.min } }  // leeg
        XCTAssertNil(Cache.restore(s, now: now))
    }

    func testExtraSnapshot() throws {
        let now = 1796211600
        let place = Extra.tempStations[0]
        let info = Extra.Info(temp: Extra.Temp(place: place, km: 3.2, value: 7.1, time: now - 600, change24h: -0.4),
                              flows: [Extra.Flow(river: Extra.rivers[0], value: 1110, time: now - 600,
                                                 in24h: 1150, peak: 1200, peakTime: now + 86400)],
                              fetchedAt: now)
        let data = try PropertyListEncoder().encode(Cache.ExtraSnapshot(code: "x", info: info))
        let s = try PropertyListDecoder().decode(Cache.ExtraSnapshot.self, from: data)
        let r = try XCTUnwrap(Cache.restoreExtra(s, code: "x", now: now + 60))
        XCTAssertEqual(r.temp?.value, 7.1)
        XCTAssertEqual(r.temp?.place.code, place.code)
        XCTAssertEqual(r.temp?.change24h, -0.4)
        XCTAssertEqual(r.flows.first?.river.label, "Rijn")
        XCTAssertEqual(r.flows.first?.peakTime, now + 86400)
        XCTAssertNil(Cache.restoreExtra(s, code: "y", now: now))  // ander meetpunt
        XCTAssertNil(Cache.restoreExtra(s, code: "x", now: now + Cache.extraMaxAgeSeconds))  // te oud
    }
}
