import Foundation
import os

/// Ophalen bij de openbare Waterwebservices van Rijkswaterstaat (geen account of sleutel nodig).
/// Meting, verwachting en astronomisch getij, 48 uur terug tot 48 uur vooruit. De eerste keer in
/// één verzoek zonder ProcesType: Rijkswaterstaat geeft dan alle drie de reeksen terug, apart per
/// ProcesType (getest 10 dec 2026: zelfde grootte als drie losse verzoeken, maar één verbinding).
/// Bij verversen wordt alleen het nieuwe stuk opgehaald, per reeks en tegelijk (zie `update`).
enum Rws {
    static let urlWaarnemingen = URL(string:
        "https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen")!
    static let procesType = ["meting", "verwachting", "astronomisch"]
    /// Reeksnummer voor een verzoek zonder ProcesType: alle drie de reeksen in één antwoord.
    static let allSeries = -1

    static func seriesName(_ series: Int) -> String {
        procesType.indices.contains(series) ? procesType[series] : "waterstand"
    }

    /// Fout met een melding die op het scherm kan (bijvoorbeeld "meting: HTTP 500").
    struct RwsError: Error {
        let message: String
    }

    /// Groter antwoord dan dit wordt geweigerd (normaal 80 tot 170 kB).
    static let maxResponseBytes = 4 * 1024 * 1024

    /// Tijd en hoeveelheid van elke verversing, te lezen in Console.app of met
    /// `xcrun simctl spawn booted log stream --predicate 'subsystem == "io.github.docnl.waterstand"'`.
    static let log = Logger(subsystem: "io.github.docnl.waterstand", category: "rws")

    /// Een op te halen stuk van een reeks: meetpunt, reeks en periode.
    struct Part: Sendable {
        let code: String
        let series: Int
        let from: Int
        let to: Int
    }

    /// Haalt de stukken tegelijk op (de server antwoordt per reeks in 0,1 tot 0,7 s; zo wacht je
    /// alleen op de traagste) en zet ze daarna op volgorde in het raster.
    static func fetchParts(_ parts: [Part], into out: WaterData) async throws {
        let start = Date()
        let payloads = try await withThrowingTaskGroup(of: (Int, Data?).self) { group -> [Data?] in
            for (i, p) in parts.enumerated() {
                group.addTask {
                    let data = try await fetchPayload(p)
                    return (i, data)
                }
            }
            var r = [Data?](repeating: nil, count: parts.count)
            for try await (i, d) in group { r[i] = d }
            return r
        }
        var bytes = 0
        for (i, p) in parts.enumerated() {
            guard let data = payloads[i] else { continue }  // geen gegevens in deze periode
            bytes += data.count
            guard storeMeasurements(data, p.series, out) != nil else {
                throw RwsError(message: "\(seriesName(p.series)): \(L("onleesbaar antwoord"))")
            }
        }
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        log.notice("\(parts.count, privacy: .public) verzoeken, \(bytes / 1024, privacy: .public) kB, \(ms, privacy: .public) ms")
    }

    /// Haalt alle drie de reeksen op, in één verzoek. De meting loopt vanzelf tot nu.
    static func fetchAll(_ code: String, now: Int) async throws -> WaterData {
        let d = WaterData(now: now)
        try await fetchParts([Part(code: code, series: allSeries, from: d.gridStart, to: d.gridEnd)], into: d)
        d.valid = true
        d.fullFetchAt = now
        return d
    }

    /// Na zoveel tijd wordt bij verversen weer alles opgehaald in plaats van alleen het nieuwe stuk.
    static let fullRefreshSeconds = 3 * 3600
    /// De verwachting wordt bij verversen vanaf zoveel terug opnieuw opgehaald (die wordt bijgesteld).
    static let forecastOverlapSeconds = 3 * 3600
    /// De meting vanaf zoveel voor de laatste meting (late of gecorrigeerde waarden).
    static let measurementOverlapSeconds = 3600

    /// Of `update` kan in plaats van een volledige `fetchAll`.
    static func canUpdate(_ prev: WaterData, now: Int) -> Bool {
        prev.valid && prev.fullFetchAt > 0 && now >= prev.fullFetchAt
            && now - prev.fullFetchAt < fullRefreshSeconds && prev.hasSeries(WaterData.meting)
    }

    /// De stukken die `update` ophaalt. Apart, zodat het zonder netwerk te testen is.
    static func updateParts(_ code: String, prev: WaterData, next d: WaterData, now: Int) -> [Part] {
        var parts = [Part]()
        let mFrom = max(d.gridStart, prev.lastMeasurementTime - measurementOverlapSeconds)
        parts.append(Part(code: code, series: WaterData.meting, from: mFrom, to: now))
        let vFrom = prev.hasSeries(WaterData.verwachting) ? max(d.gridStart, now - forecastOverlapSeconds) : d.gridStart
        parts.append(Part(code: code, series: WaterData.verwachting, from: vFrom, to: d.gridEnd))
        if prev.hasSeries(WaterData.astronomisch) {
            // Astronomisch getij verandert nooit: alleen het stuk dat er aan het eind bij komt
            let aFrom = max(d.gridStart, prev.gridEnd)
            if aFrom < d.gridEnd {
                parts.append(Part(code: prev.astroFrom?.code ?? code, series: WaterData.astronomisch,
                                  from: aFrom, to: d.gridEnd))
            }
        }
        return parts
    }

    /// Ververst alleen wat nieuw is: meting vanaf een uur voor de laatste meting, verwachting vanaf
    /// drie uur terug en van het astronomisch getij alleen het stuk dat er aan het eind bij komt.
    /// Wat al bekend was schuift mee naar het nieuwe raster.
    static func update(_ code: String, prev: WaterData, now: Int) async throws -> WaterData {
        // Duitse meetpunten: kleine antwoorden, gewoon alles opnieuw
        if code.hasPrefix(Pegel.prefix) { return behoud(prev, in: try await Pegel.fetchAll(code, now: now), now: now) }
        if code.hasPrefix(Hic.prefix) { return behoud(prev, in: try await Hic.fetchAll(code, now: now), now: now) }
        let d = WaterData.rebase(prev, now: now)
        try await fetchParts(updateParts(code, prev: prev, next: d, now: now), into: d)
        d.valid = true
        return d
    }

    /// Na een antwoord waarin een reeks ontbrak die we wel hadden, wordt na zoveel tijd weer alles opgehaald.
    static let retryFullSeconds = 15 * 60

    /// Houdt reeksen die in een volledig antwoord helemaal ontbreken (storing bij de bron) uit `prev`.
    static func behoud(_ prev: WaterData?, in d: WaterData, now: Int) -> WaterData {
        if d.vulAan(prev) && d.fullFetchAt > 0 { d.fullFetchAt = now - fullRefreshSeconds + retryFullSeconds }
        return d
    }

    /// Meetpunt verder dan dit telt niet als vervanger voor een ontbrekende reeks.
    static let fallbackKm = 15.0

    struct Result {
        let station: Stations.Station
        let data: WaterData
    }

    /// Haalt de gegevens van een meetpunt op en vangt ontbrekende reeksen op. Bij automatische
    /// keuze zonder metingen wordt het volgende meetpunt in de buurt geprobeerd; ontbreekt alleen
    /// het astronomisch getij, dan komt dat van het dichtstbijzijnde meetpunt binnen 15 km.
    /// `bekend`: wat we van dit meetpunt al hadden, voor reeksen die nu ontbreken (zie `behoud`).
    static func fetchWithFallback(_ station: Stations.Station, auto: Bool, lat: Double, lon: Double,
                                  now: Int, bekend: WaterData? = nil) async throws -> Result {
        switch station.land {
        case .de: return Result(station: station, data: behoud(bekend, in: try await Pegel.fetchAll(station.code, now: now), now: now))
        case .be: return Result(station: station, data: behoud(bekend, in: try await Hic.fetchAll(station.code, now: now), now: now))
        case .nl: break
        }
        var st = station
        var d = try await fetchAll(st.code, now: now)
        if auto && !d.hasSeries(WaterData.meting) && !lat.isNaN {
            var tries = 0
            for other in Stations.byDistance(lat, lon) {
                if other === st || !other.full || other.land != .nl || tries >= 3 { continue }
                if Stations.distanceKm(lat, lon, other) > Stations.distanceKm(lat, lon, st) + fallbackKm { break }
                tries += 1
                let o = try await fetchAll(other.code, now: now)
                if o.hasSeries(WaterData.meting) {
                    st = other
                    d = o
                    break
                }
            }
        }
        if !d.hasSeries(WaterData.astronomisch) && st.has(Stations.T) {
            for other in Stations.byDistance(st.lat, st.lon) {
                if other === st || !other.has(Stations.A) || other.land != .nl
                    || other.has(Stations.M) != st.has(Stations.M) { continue }  // geen NAP en MSL door elkaar
                if Stations.distanceKm(st.lat, st.lon, other) > fallbackKm { break }
                try await fetchParts([Part(code: other.code, series: WaterData.astronomisch,
                                           from: d.gridStart, to: d.gridEnd)], into: d)
                if d.hasSeries(WaterData.astronomisch) {
                    d.astroFrom = other
                    break
                }
            }
        }
        return Result(station: st, data: st === station ? behoud(bekend, in: d, now: now) : d)
    }

    static func requestBody(_ code: String, _ series: Int, _ from: Int, _ to: Int) -> Data {
        var aquo: [String: Any] = [
            "Compartiment": ["Code": "OW"],
            "Grootheid": ["Code": "WATHTE"],
            "Hoedanigheid": ["Code": Stations.find(code)?.hoedanigheid ?? "NAP"],
        ]
        if procesType.indices.contains(series) { aquo["ProcesType"] = procesType[series] }
        let body: [String: Any] = [
            "Locatie": ["Code": code],
            "AquoPlusWaarnemingMetadata": ["AquoMetadata": aquo],
            "Periode": [
                "Begindatumtijd": WaterData.formatIsoTime(from),
                "Einddatumtijd": WaterData.formatIsoTime(to),
            ],
        ]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }

    /// Instellingen voor alle verbindingen van de app: niets op schijf (geen URL-cache, cookies of
    /// inloggegevens; de app heeft een eigen cache met alleen getallen), minimaal TLS 1.2 en
    /// vaste time-outs. Tests zetten hier een nep-netwerk in (`protocolClasses`).
    static func configuration() -> URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 60
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.urlCredentialStorage = nil
        c.tlsMinimumSupportedProtocolVersion = .TLSv12
        c.httpMaximumConnectionsPerHost = 6
        return c
    }

    /// Een gedeelde sessie voor Rijkswaterstaat (ook voor Extra en de vaarplanner), zodat alle
    /// verzoeken dezelfde open TLS-verbinding(en) gebruiken. Alleen tests vervangen hem.
    nonisolated(unsafe) static var session = URLSession(configuration: configuration())

    /// Een POST naar Rijkswaterstaat; het antwoord, of nil bij HTTP 204 (geen gegevens).
    /// URLSession houdt de verbinding open, dus de verzoeken delen een TLS-verbinding.
    private static func fetchPayload(_ p: Part) async throws -> Data? {
        try await post(request(requestBody(p.code, p.series, p.from, p.to)), label: seriesName(p.series))
    }

    /// Voert een verzoek uit en controleert status en grootte. nil bij HTTP 204 (geen gegevens).
    static func post(_ req: URLRequest, label: String) async throws -> Data? {
        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 204 { return nil }
        if status != 200 { throw RwsError(message: "\(label): HTTP \(status)") }
        if data.count > maxResponseBytes { throw RwsError(message: "\(label): \(L("antwoord te groot"))") }
        return data
    }

    /// POST-verzoek naar de Waterwebservices met een JSON-body.
    static func request(_ body: Data) -> URLRequest {
        var req = URLRequest(url: urlWaarnemingen)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = body
        return req
    }

    /// Zet alle metingen uit een JSON-antwoord in het raster. Geeft het aantal geplaatste
    /// waarden, of nil als het antwoord geen JSON is. Bij `allSeries` bepaalt het ProcesType van
    /// elk blok in het antwoord in welke reeks de waarden komen.
    @discardableResult
    static func storeMeasurements(_ payload: Data, _ series: Int, _ out: WaterData) -> Int? {
        guard let doc = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] else { return nil }
        guard let lijst = doc["WaarnemingenLijst"] as? [[String: Any]] else { return 0 }
        var count = 0
        for w in lijst {
            var series = series
            if series == allSeries {
                let aquo = w["AquoMetadata"] as? [String: Any]
                guard let pt = aquo?["ProcesType"] as? String,
                      let i = procesType.firstIndex(of: pt) else { continue }
                series = i
            }
            guard let metingen = w["MetingenLijst"] as? [[String: Any]] else { continue }
            for m in metingen {
                guard let mw = m["Meetwaarde"] as? [String: Any],
                      let num = mw["Waarde_Numeriek"] as? NSNumber,
                      let tijd = m["Tijdstip"] as? String,
                      let t = WaterData.parseIsoTime(tijd) else { continue }
                if out.put(series, t, num.doubleValue) { count += 1 }
            }
        }
        return count
    }
}
