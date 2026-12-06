import Foundation

/// Ophalen bij de openbare Waterwebservices van Rijkswaterstaat (geen account of sleutel nodig).
/// Drie aanvragen per verversing: meting, verwachting en astronomisch getij, 48 uur terug tot
/// 48 uur vooruit. Zelfde aanpak als Rws.java van de Android-app.
enum Rws {
    static let urlWaarnemingen = URL(string:
        "https://ddapi20-waterwebservices.rijkswaterstaat.nl/ONLINEWAARNEMINGENSERVICES/OphalenWaarnemingen")!
    static let procesType = ["meting", "verwachting", "astronomisch"]

    /// Fout met een melding die op het scherm kan (bijvoorbeeld "meting: HTTP 500").
    struct RwsError: Error {
        let message: String
    }

    /// Haalt alle drie de reeksen op.
    static func fetchAll(_ code: String, now: Int) async throws -> WaterData {
        let d = WaterData(now: now)
        try await fetchSeries(code, WaterData.meting, d.gridStart, now, d)
        try await fetchSeries(code, WaterData.verwachting, d.gridStart, d.gridEnd, d)
        try await fetchSeries(code, WaterData.astronomisch, d.gridStart, d.gridEnd, d)
        d.valid = true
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
    static func fetchWithFallback(_ station: Stations.Station, auto: Bool, lat: Double, lon: Double,
                                  now: Int) async throws -> Result {
        var st = station
        var d = try await fetchAll(st.code, now: now)
        if auto && !d.hasSeries(WaterData.meting) && !lat.isNaN {
            var tries = 0
            for other in Stations.byDistance(lat, lon) {
                if other === st || !other.full || tries >= 3 { continue }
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
                if other === st || !other.has(Stations.A) { continue }
                if Stations.distanceKm(st.lat, st.lon, other) > fallbackKm { break }
                try await fetchSeries(other.code, WaterData.astronomisch, d.gridStart, d.gridEnd, d)
                if d.hasSeries(WaterData.astronomisch) {
                    d.astroFrom = other
                    break
                }
            }
        }
        return Result(station: st, data: d)
    }

    static func requestBody(_ code: String, _ series: Int, _ from: Int, _ to: Int) -> Data {
        let body: [String: Any] = [
            "Locatie": ["Code": code],
            "AquoPlusWaarnemingMetadata": [
                "AquoMetadata": [
                    "Compartiment": ["Code": "OW"],
                    "Grootheid": ["Code": "WATHTE"],
                    "Hoedanigheid": ["Code": "NAP"],
                    "ProcesType": procesType[series],
                ],
            ],
            "Periode": [
                "Begindatumtijd": WaterData.formatIsoTime(from),
                "Einddatumtijd": WaterData.formatIsoTime(to),
            ],
        ]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 60
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    private static func fetchSeries(_ code: String, _ series: Int, _ from: Int, _ to: Int,
                                    _ out: WaterData) async throws {
        let name = procesType[series]
        var req = URLRequest(url: urlWaarnemingen)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = requestBody(code, series, from, to)
        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 204 { return }  // geen gegevens in deze periode
        if status != 200 { throw RwsError(message: "\(name): HTTP \(status)") }
        guard storeMeasurements(data, series, out) != nil else {
            throw RwsError(message: "\(name): onleesbaar antwoord")
        }
    }

    /// Zet alle metingen uit een JSON-antwoord in het raster. Geeft het aantal geplaatste
    /// waarden, of nil als het antwoord geen JSON is.
    @discardableResult
    static func storeMeasurements(_ payload: Data, _ series: Int, _ out: WaterData) -> Int? {
        guard let doc = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] else { return nil }
        guard let lijst = doc["WaarnemingenLijst"] as? [[String: Any]] else { return 0 }
        var count = 0
        for w in lijst {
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
