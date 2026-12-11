import XCTest
@testable import WaterstandCore

/// Ophalen bij Rijkswaterstaat: verzoeken, verwerken van antwoorden, alleen het nieuwe stuk
/// verversen en fouten. Het netwerk is nagebootst (StubProtocol); niets gaat het internet op.
final class RwsTests: XCTestCase {
    override func tearDown() {
        StubProtocol.uninstall()
        super.tearDown()
    }

    // MARK: Verzoek en antwoord

    func testRequestBody() throws {
        let body = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Rws.requestBody("hoekvanholland", WaterData.verwachting, 1796211600, 1796215200)) as? [String: Any])
        XCTAssertEqual(body.locatie, "hoekvanholland")
        XCTAssertEqual(body.procesType, "verwachting")
        XCTAssertEqual(body.grootheid, "WATHTE")
        XCTAssertEqual(body.periode?.0, 1796211600)
        XCTAssertEqual(body.periode?.1, 1796215200)
        let req = Rws.request(Data())
        XCTAssertEqual(req.httpMethod, "POST")
        XCTAssertEqual(req.url?.scheme, "https")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Content-Type"), "application/json")
    }

    func testStoreMeasurementsFixtures() throws {
        let d = WaterData(now: T.time("2026-12-02T14:43:17Z"))
        let n = Rws.storeMeasurements(try T.fixture("hoekvanholland_meting.json"), WaterData.meting, d)
        XCTAssertGreaterThan(n ?? 0, 60)
        XCTAssertEqual(d.lastMeasurement, -37)
    }

    func testStoreMeasurementsBadInput() {
        let bad = [
            "{}", #"{"WaarnemingenLijst":null}"#,
            #"{"WaarnemingenLijst":[{"MetingenLijst":[{"Tijdstip":"nonsens","Meetwaarde":{"Waarde_Numeriek":12}}]}]}"#,
            #"{"WaarnemingenLijst":[{"MetingenLijst":[{"Tijdstip":"2026-12-02T12:40:00.000+01:00","Meetwaarde":{}}]}]}"#,
            #"{"WaarnemingenLijst":[{"MetingenLijst":[{"Tijdstip":"2026-12-02T12:40:00.000+01:00","Meetwaarde":{"Waarde_Numeriek":999999999}}]}]}"#,
            #"{"WaarnemingenLijst":[{"MetingenLijst":[{"Tijdstip":"2026-12-02T12:40:00.000+01:00","Meetwaarde":{"Waarde_Numeriek":"12"}}]}]}"#,
            #"{"WaarnemingenLijst":[{"MetingenLijst":[{"Tijdstip":"1990-01-01T00:00:00Z","Meetwaarde":{"Waarde_Numeriek":1}}]}]}"#,
        ]
        for json in bad {
            let d = WaterData(now: 1796211600)
            XCTAssertEqual(Rws.storeMeasurements(Data(json.utf8), WaterData.meting, d), 0, json)
            XCTAssertFalse(d.hasSeries(WaterData.meting))
        }
        // Geen JSON (bijvoorbeeld een HTML-foutpagina): nil, dat wordt een foutmelding
        XCTAssertNil(Rws.storeMeasurements(Data("<html>".utf8), WaterData.meting, WaterData(now: 0)))
        XCTAssertNil(Rws.storeMeasurements(Data("[1,2]".utf8), WaterData.meting, WaterData(now: 0)))
    }

    // MARK: Alleen het nieuwe stuk verversen

    private func fetched(_ now: Int) -> WaterData {
        let d = WaterData(now: now)
        for i in 0...WaterData.nowSlot { d.put(WaterData.meting, d.timeOf(i), 10) }
        for i in 0..<WaterData.gridSlots {
            d.put(WaterData.verwachting, d.timeOf(i), 20)
            d.put(WaterData.astronomisch, d.timeOf(i), 30)
        }
        d.valid = true
        d.fullFetchAt = now
        return d
    }

    func testCanUpdate() {
        let now = 1796211600
        let d = fetched(now)
        XCTAssertTrue(Rws.canUpdate(d, now: now + 300))
        XCTAssertFalse(Rws.canUpdate(d, now: now + Rws.fullRefreshSeconds))  // na 3 uur weer alles
        XCTAssertFalse(Rws.canUpdate(d, now: now - 1))  // klok teruggezet
        d.valid = false
        XCTAssertFalse(Rws.canUpdate(d, now: now + 300))
        let leeg = WaterData(now: now)
        leeg.valid = true
        leeg.fullFetchAt = now
        XCTAssertFalse(Rws.canUpdate(leeg, now: now + 300))  // zonder meting
    }

    func testUpdateParts() {
        let now = 1796211600
        let prev = fetched(now)
        let later = now + 600
        let next = WaterData.rebase(prev, now: later)
        let parts = Rws.updateParts("x", prev: prev, next: next, now: later)
        XCTAssertEqual(parts.count, 3)
        XCTAssertEqual(parts[0].series, WaterData.meting)
        XCTAssertEqual(parts[0].from, prev.lastMeasurementTime - Rws.measurementOverlapSeconds)
        XCTAssertEqual(parts[0].to, later)
        XCTAssertEqual(parts[1].series, WaterData.verwachting)
        XCTAssertEqual(parts[1].from, later - Rws.forecastOverlapSeconds)
        XCTAssertEqual(parts[1].to, next.gridEnd)
        XCTAssertEqual(parts[2].series, WaterData.astronomisch)
        XCTAssertEqual(parts[2].from, prev.gridEnd)  // alleen het nieuwe stukje aan het eind
        XCTAssertEqual(parts[2].to, next.gridEnd)
        // Binnen hetzelfde slot: geen nieuw stuk astronomisch getij
        XCTAssertEqual(Rws.updateParts("x", prev: prev, next: WaterData.rebase(prev, now: now + 60), now: now + 60).count, 2)
    }

    // MARK: Met nagebootst netwerk

    /// Antwoordt per reeks met een vaste waarde op elk slot van de gevraagde periode. Een verzoek
    /// zonder ProcesType ("waterstand") krijgt alle gevraagde reeksen in één antwoord.
    private func installSeries(_ values: [String: Double], status: [String: Int] = [:]) {
        StubProtocol.install { _, body in
            let p = body.procesType ?? "waterstand"
            if let s = status[p] { return .init(status: s) }
            guard let (from, to) = body.periode else { return .init(status: 204) }
            func pts(_ v: Double) -> [(Int, Double)] {
                stride(from: (from + 599) / 600 * 600, through: to, by: 600).map { ($0, v) }
            }
            if body.procesType == nil {
                let blocks = Rws.procesType.compactMap { n in values[n].map { (n, pts($0)) } }
                return blocks.isEmpty ? .init(status: 204) : .init(body: T.rwsJSON(blocks))
            }
            guard let v = values[p] else { return .init(status: 204) }
            return .init(body: T.rwsJSON([pts(v)]))
        }
    }

    func testFetchAll() async throws {
        installSeries(["meting": 12, "verwachting": 15, "astronomisch": 30])
        let now = 1796211600 + 77
        let d = try await Rws.fetchAll("hoekvanholland", now: now)
        XCTAssertTrue(d.valid)
        XCTAssertEqual(d.fullFetchAt, now)
        XCTAssertEqual(d.lastMeasurement, 12)
        XCTAssertTrue(d.hasSeries(WaterData.verwachting))
        XCTAssertEqual(d.valueAt(WaterData.astronomisch, WaterData.gridSlots - 1), 30)
        let reqs = StubProtocol.requests
        XCTAssertEqual(reqs.count, 1)  // één verzoek zonder ProcesType geeft alle drie de reeksen
        XCTAssertNil(reqs.first?.body.procesType)
        XCTAssertTrue(reqs.allSatisfy { $0.url == Rws.urlWaarnemingen && $0.body.locatie == "hoekvanholland" })
    }

    func testFetchAllNoForecastIsNotAnError() async throws {
        installSeries(["meting": 5])  // alleen een meting (meer, kanaal): 204 voor de rest
        let d = try await Rws.fetchAll("x", now: 1796211600)
        XCTAssertTrue(d.valid)
        XCTAssertEqual(d.lastMeasurement, 5)
        XCTAssertFalse(d.hasSeries(WaterData.verwachting))
        XCTAssertFalse(d.hasSeries(WaterData.astronomisch))
    }

    func testFetchAllHttpError() async {
        installSeries(["meting": 5, "astronomisch": 1], status: ["waterstand": 500])
        do {
            _ = try await Rws.fetchAll("x", now: 1796211600)
            XCTFail("fout verwacht")
        } catch let e as Rws.RwsError {
            XCTAssertEqual(e.message, "waterstand: HTTP 500")
        } catch {
            XCTFail("onverwachte fout \(error)")
        }
    }

    func testFetchAllRejectsGarbageAndHugeAnswers() async {
        StubProtocol.install { _, _ in .init(body: Data("<html>onderhoud</html>".utf8)) }
        do {
            _ = try await Rws.fetchAll("x", now: 1796211600)
            XCTFail("fout verwacht")
        } catch let e as Rws.RwsError {
            XCTAssertTrue(e.message.hasSuffix("onleesbaar antwoord"), e.message)
        } catch { XCTFail("\(error)") }

        StubProtocol.install { _, _ in .init(body: Data(count: Rws.maxResponseBytes + 1)) }
        do {
            _ = try await Rws.fetchAll("x", now: 1796211600)
            XCTFail("fout verwacht")
        } catch let e as Rws.RwsError {
            XCTAssertTrue(e.message.hasSuffix("antwoord te groot"), e.message)
        } catch { XCTFail("\(error)") }
    }

    /// Bij verversen gaan de drie losse verzoeken tegelijk: met 300 ms per antwoord duurt het geen 900 ms.
    func testUpdateRunsInParallel() async throws {
        StubProtocol.install { _, body in
            guard let (from, to) = body.periode else { return .init(status: 204) }
            let pts = stride(from: (from + 599) / 600 * 600, through: to, by: 600).map { ($0, 1.0) }
            return .init(body: T.rwsJSON([pts]), delay: 0.3)
        }
        let now = 1796211600
        let start = Date()
        _ = try await Rws.update("x", prev: fetched(now), now: now + 900)
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.75)
        XCTAssertEqual(StubProtocol.maxRunning, 3)
    }

    func testUpdateFetchesOnlyNewPart() async throws {
        installSeries(["meting": 11, "verwachting": 21, "astronomisch": 31])
        let now = 1796211600
        let prev = fetched(now)
        let later = now + 900
        let d = try await Rws.update("x", prev: prev, now: later)
        XCTAssertTrue(d.valid)
        XCTAssertEqual(d.fullFetchAt, now)  // geen volledige ophaalronde
        XCTAssertEqual(d.lastMeasurement, 11)
        // Oude verwachting blijft staan waar niet opnieuw opgehaald; nieuw stuk is 21
        let oldSlot = (now - 5 * 3600 - d.gridStart) / 600
        XCTAssertEqual(d.values[WaterData.verwachting][oldSlot], 20)
        XCTAssertEqual(d.values[WaterData.verwachting][WaterData.nowSlot + 1], 21)
        XCTAssertEqual(d.values[WaterData.astronomisch][WaterData.nowSlot], 30)
        XCTAssertEqual(d.values[WaterData.astronomisch][WaterData.gridSlots - 1], 31)
        // Samen veel kleiner dan drie keer 96 uur
        let hours = StubProtocol.requests.compactMap { $0.body.periode }.map { Double($0.1 - $0.0) / 3600 }
        XCTAssertEqual(hours.count, 3)
        XCTAssertLessThan(hours.reduce(0, +), 60)
    }

    /// Getijstation zonder astronomisch getij: dat komt van het dichtstbijzijnde meetpunt
    /// binnen 15 km dat het wel levert.
    func testAstronomicalFromNeighbour() async throws {
        guard let (st, buur) = Stations.all.lazy.compactMap({ s -> (Stations.Station, Stations.Station)? in
            guard s.has(Stations.T), s.land == .nl else { return nil }
            guard let b = Stations.byDistance(s.lat, s.lon).first(where: {
                      $0 !== s && $0.has(Stations.A) && $0.land == .nl && $0.has(Stations.M) == s.has(Stations.M) }),
                  Stations.distanceKm(s.lat, s.lon, b) <= Rws.fallbackKm else { return nil }
            return (s, b)
        }).first else { throw XCTSkip("geen getijstation met buur in de lijst") }
        StubProtocol.install { _, body in
            guard let (from, to) = body.periode else { return .init(status: 204) }
            let pts = stride(from: (from + 599) / 600 * 600, through: min(to, 1796211600), by: 600).map { ($0, 7.0) }
            let fut = stride(from: (from + 599) / 600 * 600, through: to, by: 600).map { ($0, 7.0) }
            switch body.procesType {
            case nil:  // eigen meetpunt: meting en verwachting, geen astronomisch getij
                return .init(body: T.rwsJSON([("meting", pts), ("verwachting", fut)]))
            case "astronomisch" where body.locatie == buur.code:
                return .init(body: T.rwsJSON([fut]))
            default:
                return .init(status: 204)
            }
        }
        let r = try await Rws.fetchWithFallback(st, auto: false, lat: .nan, lon: .nan, now: 1796211600)
        XCTAssertTrue(r.station === st)
        XCTAssertTrue(r.data.hasSeries(WaterData.astronomisch))
        XCTAssertTrue(r.data.astroFrom === buur)
    }
}
