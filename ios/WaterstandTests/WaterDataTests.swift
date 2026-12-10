import XCTest
@testable import WaterstandCore

/// Raster, tijd, hoog- en laagwater, grenzen en maan. Dezelfde gevallen en uitkomsten als de
/// pc-tests van de firmware (test/host/test_main.cpp): zo blijven app en scherm gelijk rekenen.
final class WaterDataTests: XCTestCase {
    // MARK: Tijd

    func testParseIsoTime() {
        XCTAssertEqual(WaterData.parseIsoTime("2026-12-02T12:40:00.000+01:00"), 1796211600)
        XCTAssertEqual(WaterData.parseIsoTime("2026-12-02T11:40:00Z"), 1796211600)
        XCTAssertEqual(WaterData.parseIsoTime("2026-07-01T14:00:00.000+02:00"), 1782907200)
        XCTAssertEqual(WaterData.parseIsoTime("2026-12-02T06:40:00-05:00"), 1796211600)
        XCTAssertEqual(WaterData.parseIsoTime("2026-12-02T12:40:00+0100"), 1796211600)
        XCTAssertEqual(WaterData.parseIsoTime("2028-02-29T00:00:00Z"), 1835395200)  // schrikkeldag
        XCTAssertEqual(WaterData.parseIsoTime("2026-12-02T11:40:00.123456Z"), 1796211600)
    }

    func testParseIsoTimeRejectsInvalid() {
        for s in ["2026-12-02 12:40", "", "2026-13-02T11:40:00Z", "2026-12-00T11:40:00Z",
                  "2026-12-02T24:00:00Z", "2026-12-02T11:60:00Z", "2026-12-02T11:40:00",
                  "2026-12-02T11:40:00+1", "abcd-12-02T11:40:00Z", "2026-12-02T11:40:00X",
                  "2026-12-02T11:40:00.000+01:0x"] {
            XCTAssertNil(WaterData.parseIsoTime(s), s)
        }
    }

    func testFormatIsoTimeRoundTrip() {
        XCTAssertEqual(WaterData.formatIsoTime(1796211600), "2026-12-02T11:40:00.000+00:00")
        for t in [0, 1796211600, 1835395200, 1782907200 + 59] {
            XCTAssertEqual(WaterData.parseIsoTime(WaterData.formatIsoTime(t)), t)
        }
    }

    // MARK: Raster

    func testGrid() {
        let d = WaterData(now: 1796211600 + 125)  // 11:42:05 UTC
        XCTAssertEqual(d.gridStart, 1796211600 - WaterData.nowSlot * WaterData.slotSeconds)
        XCTAssertEqual(d.gridEnd, d.gridStart + (WaterData.gridSlots - 1) * 600)
        XCTAssertTrue(d.put(WaterData.meting, 1796211600, 12.4))
        XCTAssertEqual(d.values[WaterData.meting][WaterData.nowSlot], 12)
        XCTAssertEqual(d.lastMeasurement, 12)
        XCTAssertEqual(d.lastSlot, WaterData.nowSlot)
        XCTAssertFalse(d.put(WaterData.meting, 1796211600, 999_999_999))  // ontbrekende waarde
        XCTAssertFalse(d.put(WaterData.meting, 1796211600, .nan))
        XCTAssertFalse(d.put(WaterData.verwachting, d.gridStart - 600, 1))
        XCTAssertFalse(d.put(WaterData.verwachting, d.gridStart + WaterData.gridSlots * 600, 1))
        XCTAssertTrue(d.put(WaterData.verwachting, d.gridEnd, -3))
        XCTAssertEqual(d.valueAt(WaterData.verwachting, WaterData.gridSlots - 1), -3)
        XCTAssertEqual(d.valueAt(WaterData.verwachting, WaterData.gridSlots), WaterData.noValue)
        XCTAssertEqual(d.valueAt(WaterData.verwachting, -1), WaterData.noValue)
        // Afronden naar het dichtstbijzijnde slot: 4 minuten later valt nog in hetzelfde slot
        XCTAssertTrue(d.put(WaterData.astronomisch, 1796211600 + 240, -12.6))
        XCTAssertEqual(d.values[WaterData.astronomisch][WaterData.nowSlot], -13)
        XCTAssertTrue(d.hasSeries(WaterData.astronomisch))
    }

    func testOlderMeasurementDoesNotReplaceLast() {
        let d = WaterData(now: 1796211600)
        d.put(WaterData.meting, 1796211600, 20)
        d.put(WaterData.meting, 1796211600 - 600, 10)  // komt later binnen maar is ouder
        XCTAssertEqual(d.lastMeasurement, 20)
        XCTAssertEqual(d.lastMeasurementTime, 1796211600)
    }

    func testRebaseKeepsValuesAtSameTime() {
        let now = 1796211600
        let d = WaterData(now: now)
        for i in stride(from: 0, to: WaterData.gridSlots, by: 7) {
            d.put(WaterData.verwachting, d.timeOf(i), Double(i % 200))
        }
        d.put(WaterData.meting, now, 42)
        d.fullFetchAt = now
        d.valid = true
        // 25 minuten later: raster schuift 2 of 3 slots
        let r = WaterData.rebase(d, now: now + 25 * 60)
        XCTAssertTrue(r.valid)
        XCTAssertEqual(r.fullFetchAt, now)
        XCTAssertEqual(r.lastMeasurement, 42)
        XCTAssertEqual(r.lastMeasurementTime, now)
        for i in stride(from: 0, to: WaterData.gridSlots, by: 7) {
            let t = d.timeOf(i)
            let j = (t - r.gridStart) / 600
            if j >= 0 && j < WaterData.gridSlots {
                XCTAssertEqual(r.values[WaterData.verwachting][j], i % 200, "slot \(i)")
            }
        }
        // Meer dan het hele raster verder: niets over, ook de laatste meting niet
        let far = WaterData.rebase(d, now: now + 200 * 3600)
        XCTAssertFalse(far.hasSeries(WaterData.verwachting))
        XCTAssertEqual(far.lastMeasurement, WaterData.noValue)
    }

    // MARK: Hoog- en laagwater (zelfde uitkomsten als de firmware)

    func testTidesHoekVanHolland() throws {
        let now = T.time("2026-12-02T14:43:17Z")
        let d = try T.load("hoekvanholland", now: now)
        XCTAssertEqual(d.lastMeasurement, -37)
        XCTAssertGreaterThan(d.ratePerHour(), 0)  // water stijgt weer na laagwater
        let ti = d.nextTides(now)
        XCTAssertTrue(ti.hw.valid)
        XCTAssertEqual(T.local(ti.hw.time), "21:10")
        XCTAssertEqual(ti.hw.value, 141)
        XCTAssertTrue(ti.lw.valid)
        XCTAssertEqual(T.local(ti.lw.time), "16:50")
        XCTAssertEqual(ti.lw.value, -50)
        XCTAssertTrue(ti.agger)
        XCTAssertTrue(ti.lw2.valid)
        XCTAssertEqual(T.local(ti.lw2.time), "14:30")
    }

    func testTidesDordrecht() throws {
        let now = T.time("2026-12-02T15:24:04Z")
        let ti = try T.load("dordrecht", now: now).nextTides(now)
        // Volgens Rijkswaterstaat: laagwater rond 19:07 (19 cm), hoogwater rond 23:12.
        XCTAssertEqual(T.local(ti.lw.time), "19:10")
        XCTAssertEqual(ti.lw.value, 19)
        XCTAssertEqual(T.local(ti.hw.time), "23:10")
        XCTAssertEqual(ti.hw.value, 92)
        XCTAssertFalse(ti.agger)
    }

    func testTidesWithoutData() {
        let ti = WaterData(now: 1796211600).nextTides(1796211600)
        XCTAssertFalse(ti.hw.valid)
        XCTAssertFalse(ti.lw.valid)
        XCTAssertFalse(ti.agger)
    }

    func testTidesFallBackToAstronomical() {
        let now = 1796211600
        let d = WaterData(now: now)
        for i in 0..<WaterData.gridSlots {
            let h = Double(i - WaterData.nowSlot) / 6
            d.put(WaterData.astronomisch, d.timeOf(i), 100 * cos(2 * .pi * (h - 3) / 12.4))
        }
        let ti = d.nextTides(now)
        XCTAssertTrue(ti.hw.valid)
        XCTAssertEqual(ti.hw.time, d.timeOf(WaterData.nowSlot + 18))  // 3 uur na nu
        XCTAssertEqual(ti.hw.value, 100)
        XCTAssertTrue(ti.lw.valid)
        XCTAssertEqual(ti.lw.value, -100)
    }

    /// Twee gelijke toppen met een dipje, en een tweede hogere top in hetzelfde hoogwater.
    func testTidesPlateaus() {
        let d = WaterData(now: 1796211600)
        let t0 = d.timeOf(WaterData.nowSlot)
        for i in 0..<WaterData.gridSlots {
            let h = Double(i - WaterData.nowSlot) / 6
            d.put(WaterData.verwachting, d.timeOf(i), 100 * cos(2 * .pi * (h - 6) / 12.4))
        }
        let top = WaterData.nowSlot + 6 * WaterData.slotsPerHour
        let vs = WaterData.verwachting
        for j in (top - 6)...(top + 6) { d.values[vs][j] = 80 }
        for j in [top - 3, top - 2, top - 1, top + 1, top + 2, top + 3] { d.values[vs][j] = 90 }
        d.values[vs][top] = 88
        var ti = d.nextTides(t0)
        XCTAssertEqual(ti.hw.value, 90)
        let top2 = top + 15
        for j in (top + 4)..<(top2 + 4) { d.values[vs][j] = 82 }
        d.values[vs][top2 - 1] = 94
        d.values[vs][top2] = 95
        d.values[vs][top2 + 1] = 94
        ti = d.nextTides(t0)
        XCTAssertEqual(ti.hw.value, 95)
        XCTAssertEqual(ti.hw.time, d.timeOf(top2))
    }

    // MARK: Grenzen en trend

    /// Meting +50 (30 minuten eerder +40), verwachting stijgt tot +150 en zakt dan tot −80.
    private func limitData() -> WaterData {
        let now = 1796211600
        let d = WaterData(now: now)
        d.put(WaterData.meting, now - 1800, 40)
        d.put(WaterData.meting, now, 50)
        for i in WaterData.nowSlot..<WaterData.gridSlots {
            let k = i - WaterData.nowSlot
            d.values[WaterData.verwachting][i] = k <= 60 ? 50 + k * 100 / 60 : 150 - (k - 60) * 230 / 228
        }
        d.valid = true
        return d
    }

    func testCheckLevel() {
        let d = limitData()
        var e = d.checkLevel(100)
        XCTAssertFalse(e.active)
        XCTAssertTrue(e.expected)
        XCTAssertEqual(e.time, d.timeOf(WaterData.nowSlot + 30))
        XCTAssertEqual(e.peak, 150)
        e = d.checkLevel(50)
        XCTAssertTrue(e.active)
        XCTAssertEqual(e.time, d.lastMeasurementTime)
        e = d.checkLevel(200)
        XCTAssertFalse(e.active || e.expected)
        d.valid = false
        XCTAssertFalse(d.checkLevel(100).expected)  // ongeldige gegevens: nooit een waarschuwing
    }

    func testCheckBelow() {
        let d = limitData()
        var e = d.checkBelow(-50)
        XCTAssertFalse(e.active)
        XCTAssertTrue(e.expected)
        XCTAssertEqual(e.peak, -80)
        e = d.checkBelow(60)
        XCTAssertTrue(e.active)
        XCTAssertEqual(e.time, d.lastMeasurementTime)
        XCTAssertEqual(e.peak, -80)  // laagste punt, ook uit de verwachting
        e = d.checkBelow(-100)
        XCTAssertFalse(e.active || e.expected)
    }

    func testRatePerHour() {
        let d = limitData()
        XCTAssertEqual(d.ratePerHour(), WaterData.noValue)  // geen meting een uur eerder
        d.put(WaterData.meting, 1796211600 - 3600, 20)
        XCTAssertEqual(d.ratePerHour(), 30)
        XCTAssertEqual(WaterData(now: 0).ratePerHour(), WaterData.noValue)
    }

    // MARK: Maan

    func testMoon() {
        let ill = WaterData.moonIllumination(WaterData.moonPhase(T.time("2026-12-02T15:27:00Z")))
        XCTAssertEqual(ill, 0.355, accuracy: 0.01)  // 35,5% volgens de maankalender
        XCTAssertGreaterThan(WaterData.moonPhase(T.time("2026-12-02T15:27:00Z")), 0.5)  // afnemend
        XCTAssertEqual(WaterData.moonPhase(T.time("2026-12-24T01:28:00Z")), 0.5, accuracy: 0.03)  // vol
        XCTAssertEqual(WaterData.springNeap(T.time("2026-12-02T15:30:00Z")), -1)  // doodtij
        for t in stride(from: 1796211600, to: 1796211600 + 60 * 86400, by: 7200) {
            let p = WaterData.moonPhase(t)
            XCTAssertTrue(p >= 0 && p < 1)
        }
    }
}
