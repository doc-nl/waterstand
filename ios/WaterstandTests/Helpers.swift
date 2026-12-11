import Foundation
import XCTest
@testable import WaterstandCore

/// Gedeelde hulpmiddelen voor de tests: tijden, de fixtures van de firmware-tests en een
/// nep-netwerk.
enum T {
    /// "2026-12-02T14:43:17Z" -> epoch-seconden (faalt hard bij een fout in de test zelf).
    static func time(_ s: String) -> Int {
        guard let t = WaterData.parseIsoTime(s) else { fatalError("ongeldige testtijd \(s)") }
        return t
    }

    /// "HH:mm" in Nederlandse tijd.
    static func local(_ t: Int) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: TimeInterval(t)))
        return String(format: "%02d:%02d", c.hour!, c.minute!)
    }

    /// test/fixtures in de repository: echte antwoorden van Rijkswaterstaat (2 december 2026),
    /// dezelfde als in de pc-tests van de firmware.
    static let fixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("test/fixtures")

    static func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: fixtures.appendingPathComponent(name))
    }

    /// Raster met de drie reeksen van een fixture-meetpunt.
    static func load(_ station: String, now: Int) throws -> WaterData {
        let d = WaterData(now: now)
        for (s, name) in Rws.procesType.enumerated() {
            let n = Rws.storeMeasurements(try fixture("\(station)_\(name).json"), s, d)
            XCTAssertNotNil(n)
            XCTAssertGreaterThan(n ?? 0, 60, "\(station) \(name)")
        }
        d.valid = true
        return d
    }

    /// Een JSON-antwoord van OphalenWaarnemingen met de gegeven (tijd, waarde)-paren.
    static func rwsJSON(_ series: [[(Int, Double)]]) -> Data {
        let lijst = series.map { s in
            ["MetingenLijst": s.map { ["Tijdstip": WaterData.formatIsoTime($0.0),
                                       "Meetwaarde": ["Waarde_Numeriek": $0.1]] }]
        }
        return try! JSONSerialization.data(withJSONObject: ["WaarnemingenLijst": lijst])
    }

    /// Antwoord op een verzoek zonder ProcesType: per blok het ProcesType in AquoMetadata.
    static func rwsJSON(_ blocks: [(String, [(Int, Double)])]) -> Data {
        let lijst: [[String: Any]] = blocks.map { b in
            ["AquoMetadata": ["ProcesType": b.0],
             "MetingenLijst": b.1.map { ["Tijdstip": WaterData.formatIsoTime($0.0),
                                         "Meetwaarde": ["Waarde_Numeriek": $0.1]] }]
        }
        return try! JSONSerialization.data(withJSONObject: ["WaarnemingenLijst": lijst])
    }
}

/// Nep-netwerk: onderschept alle verzoeken van `Rws.session` en antwoordt met wat de test
/// opgeeft. Houdt bij welke verzoeken er kwamen en hoeveel er tegelijk liepen.
final class StubProtocol: URLProtocol {
    struct Reply {
        var status = 200
        var body = Data()
        var delay: TimeInterval = 0
    }

    struct Seen {
        let url: URL
        let body: [String: Any]
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: ((URLRequest, [String: Any]) -> Reply)?
    nonisolated(unsafe) private static var seen: [Seen] = []
    nonisolated(unsafe) private static var running = 0
    nonisolated(unsafe) private(set) static var maxRunning = 0

    /// Zet het nep-netwerk aan voor `Rws.session` (en daarmee Extra en de vaarplanner).
    static func install(_ h: @escaping (URLRequest, [String: Any]) -> Reply) {
        lock.lock()
        handler = h
        seen = []
        running = 0
        maxRunning = 0
        lock.unlock()
        let c = Rws.configuration()
        c.protocolClasses = [StubProtocol.self]
        Rws.session = URLSession(configuration: c)
    }

    static func uninstall() {
        Rws.session = URLSession(configuration: Rws.configuration())
        lock.lock()
        handler = nil
        lock.unlock()
    }

    static var requests: [Seen] {
        lock.lock()
        defer { lock.unlock() }
        return seen
    }

    /// De JSON-body van een verzoek (URLSession geeft die als stream door).
    private static func body(_ r: URLRequest) -> [String: Any] {
        var data = r.httpBody ?? Data()
        if data.isEmpty, let s = r.httpBodyStream {
            s.open()
            var buf = [UInt8](repeating: 0, count: 4096)
            while s.hasBytesAvailable {
                let n = s.read(&buf, maxLength: buf.count)
                if n <= 0 { break }
                data.append(buf, count: n)
            }
            s.close()
        }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let b = StubProtocol.body(request)
        StubProtocol.lock.lock()
        StubProtocol.seen.append(Seen(url: request.url!, body: b))
        StubProtocol.running += 1
        StubProtocol.maxRunning = max(StubProtocol.maxRunning, StubProtocol.running)
        let h = StubProtocol.handler
        StubProtocol.lock.unlock()
        let reply = h?(request, b) ?? Reply(status: 500)
        DispatchQueue.global().asyncAfter(deadline: .now() + reply.delay) { [self] in
            StubProtocol.lock.lock()
            StubProtocol.running -= 1
            StubProtocol.lock.unlock()
            let resp = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: reply.body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

extension Dictionary where Key == String, Value == Any {
    /// ProcesType uit een verzoek aan OphalenWaarnemingen.
    var procesType: String? {
        ((self["AquoPlusWaarnemingMetadata"] as? [String: Any])?["AquoMetadata"] as? [String: Any])?["ProcesType"] as? String
    }

    var grootheid: String? {
        (((self["AquoPlusWaarnemingMetadata"] as? [String: Any])?["AquoMetadata"] as? [String: Any])?["Grootheid"]
            as? [String: Any])?["Code"] as? String
    }

    var locatie: String? { (self["Locatie"] as? [String: Any])?["Code"] as? String }

    var periode: (Int, Int)? {
        guard let p = self["Periode"] as? [String: Any], let b = p["Begindatumtijd"] as? String,
              let e = p["Einddatumtijd"] as? String, let tb = WaterData.parseIsoTime(b),
              let te = WaterData.parseIsoTime(e) else { return nil }
        return (tb, te)
    }
}
