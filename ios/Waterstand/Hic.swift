import Foundation
import os

/// Belgische getijpunten (Zeeschelde, zijrivieren en kust) via de webservices van het
/// Hydrologisch Informatiecentrum (HIC) van het Waterbouwkundig Laboratorium, Vlaanderen.
///
/// Per meetpunt drie reeksen in één verzoek: meting (Pv.10, elke 10 minuten), verwachting
/// (KT-Last, elke 5 minuten, ongeveer 2,5 dag vooruit en ook terug) en astronomisch getij
/// (Astro.10 of Astro.05). Waarden in m TAW; de app toont cm TAW.
///
/// Let op: het HIC staat vrij gebruik toe voor sporadisch, handmatig opvragen; voor
/// geautomatiseerd gebruik vragen ze een token aan te vragen. Marc koos (8 dec 2026) om eerst
/// zonder token te beginnen en het token aan te vragen als het goed werkt.
/// Bronvermelding verplicht: zie `bron`.
enum Hic {
    static let base = "https://hicws.vlaanderen.be/KiWIS/KiWIS?service=kisters&type=queryServices&datasource=4&format=json"
    static let infoURL = URL(string: "https://hicws.vlaanderen.be/")!
    static var bron: String { L("Waterbouwkundig Laboratorium, metingen en voorspellingen uit de databank van het Hydrologisch InformatieCentrum") }
    static let prefix = "be."

    static let log = Logger(subsystem: "io.github.docnl.waterstand", category: "hic")

    /// Reeksen van een meetpunt (ts_id's).
    struct Reeksen {
        let meting: String, verwachting: String, astro: String
    }

    // Opgezocht op 8 dec 2026 in de groepen 156163 (waterstand), 354718 (astronomisch) en de
    // reeksen KT-Last (verwachting). Nederlandse punten (Vlissingen, Terneuzen, Hansweert, Bath)
    // staan al bij Rijkswaterstaat; Wintam en Boom hebben geen lopende meting.
    private static let lijst: [(no: String, naam: String, water: String, lat: Double, lon: Double, r: Reeksen)] = [
        ("ZLD-1069", "Zeebrugge", "Noordzee", 51.3464, 3.2004, Reeksen(meting: "56189010", verwachting: "96872010", astro: "88658010")),
        ("OST-1069", "Oostende", "Noordzee", 51.2343, 2.9267, Reeksen(meting: "55175010", verwachting: "96861010", astro: "84306010")),
        ("NPT-1069", "Nieuwpoort", "Noordzee", 51.1500, 2.7281, Reeksen(meting: "55150010", verwachting: "96860010", astro: "88662010")),
        ("zes01a-1066", "Prosperpolder", "Zeeschelde", 51.3483, 4.2379, Reeksen(meting: "56088010", verwachting: "96862010", astro: "112702010")),
        ("zes10a-1066", "Liefkenshoek", "Zeeschelde", 51.2964, 4.2860, Reeksen(meting: "54936010", verwachting: "96854010", astro: "112672010")),
        ("zes14a-1066", "Kallosluis", "Zeeschelde", 51.2680, 4.2985, Reeksen(meting: "54606010", verwachting: "96853010", astro: "112666010")),
        ("zes21a-1066", "Antwerpen (Loodsgebouw)", "Zeeschelde", 51.2275, 4.3999, Reeksen(meting: "53989010", verwachting: "96842010", astro: "112650010")),
        ("zes28a-1066", "Hemiksem", "Zeeschelde", 51.1433, 4.3301, Reeksen(meting: "54493010", verwachting: "96851010", astro: "112662010")),
        ("zes36a-1066", "Temse", "Zeeschelde", 51.1228, 4.2187, Reeksen(meting: "55493010", verwachting: "96865010", astro: "112688010")),
        ("zes39a-1066", "Driegoten", "Zeeschelde", 51.0926, 4.1710, Reeksen(meting: "102376010", verwachting: "99057010", astro: "112656010")),
        ("zes42a-1066", "Sint-Amands", "Zeeschelde", 51.0526, 4.1972, Reeksen(meting: "55419010", verwachting: "96864010", astro: "112686010")),
        ("zes47a-1066", "Dendermonde", "Zeeschelde", 51.0346, 4.1039, Reeksen(meting: "54186010", verwachting: "96847010", astro: "112654010")),
        ("zes48y-1066", "Schoonaarde Brug", "Zeeschelde", 51.0054, 4.0121, Reeksen(meting: "129633010", verwachting: "129590010", astro: "129601010")),
        ("zes52a-1066", "Uitbergen", "Zeeschelde", 51.0127, 3.9597, Reeksen(meting: "102435010", verwachting: "99065010", astro: "112692010")),
        ("zes55c-1066", "Wetteren Brug", "Zeeschelde", 51.0071, 3.8767, Reeksen(meting: "101631010", verwachting: "101695010", astro: "112698010")),
        ("zes57a-1066", "Melle", "Zeeschelde", 51.0043, 3.8053, Reeksen(meting: "116528010", verwachting: "96858010", astro: "112678010")),
        ("dur01a-1066", "Tielrode", "Durme", 51.1096, 4.1739, Reeksen(meting: "55565010", verwachting: "96867010", astro: "112690010")),
        ("dur01x-1066", "Hamme", "Durme", 51.1063, 4.1442, Reeksen(meting: "117472010", verwachting: "117489010", astro: "123977010")),
        ("dur05a-1066", "Waasmunster Manta", "Durme", 51.1079, 4.0671, Reeksen(meting: "55854010", verwachting: "96869010", astro: "112694010")),
        ("bnt01c-1066", "Rumst", "Nete", 51.0734, 4.4244, Reeksen(meting: "114021010", verwachting: "114055010", astro: "114062010")),
        ("bnt03a-1066", "Duffel Sluis", "Nete", 51.1091, 4.5302, Reeksen(meting: "54283010", verwachting: "96848010", astro: "112658010")),
        ("bnt07a-1066", "Lier Molbrug", "Nete", 51.1264, 4.5718, Reeksen(meting: "54823010", verwachting: "96855010", astro: "112670010")),
        ("knt01a-1066", "Emblem", "Kleine Nete", 51.1580, 4.6086, Reeksen(meting: "54366010", verwachting: "96849010", astro: "112660010")),
        ("gnt02a-1066", "Kessel", "Grote Nete", 51.1272, 4.6490, Reeksen(meting: "54693010", verwachting: "99034010", astro: "112668010")),
        ("dij06a-1066", "Mechelen Benedensluis", "Dijle", 51.0338, 4.4671, Reeksen(meting: "54980010", verwachting: "96856010", astro: "112674010")),
        ("zen01a-1066", "Hombeek", "Zenne", 51.0152, 4.4489, Reeksen(meting: "54580010", verwachting: "96852010", astro: "112664010")),
        ("zen02a-1066", "Zemst", "Zenne", 50.9952, 4.4641, Reeksen(meting: "56227010", verwachting: "96873010", astro: "112704010")),
    ]

    static let stations: [Stations.Station] = lijst.map {
        Stations.Station(prefix + $0.no, $0.naam, $0.lat, $0.lon, Stations.V | Stations.A | Stations.T, nil,
                         land: .be, water: $0.water)
    }

    private static let reeksen: [String: Reeksen] = Dictionary(uniqueKeysWithValues: lijst.map { (prefix + $0.no, $0.r) })

    /// Alle drie de reeksen in één verzoek, 48 uur terug tot 48 uur vooruit.
    static func fetchAll(_ code: String, now: Int) async throws -> WaterData {
        guard let r = reeksen[code] else { throw Rws.RwsError(message: "HIC: \(L("onbekend meetpunt"))") }
        let d = WaterData(now: now)
        let start = Date()
        let path = "&request=getTimeseriesValues&ts_id=\(r.meting),\(r.verwachting),\(r.astro)"
            + "&from=\(Pegel.isoQuery(d.gridStart))&to=\(Pegel.isoQuery(d.gridEnd))"
        guard let url = URL(string: base + path) else { throw Rws.RwsError(message: "HIC: ongeldig adres") }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 { throw Rws.RwsError(message: "HIC: HTTP \(status)") }
        if data.count > Rws.maxResponseBytes { throw Rws.RwsError(message: "HIC: \(L("antwoord te groot"))") }
        guard let lijst = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            throw Rws.RwsError(message: "HIC: \(L("onleesbaar antwoord"))")
        }
        for reeks in lijst {
            guard let id = reeks["ts_id"] as? String, let rows = reeks["data"] as? [[Any]] else { continue }
            let series = id == r.meting ? WaterData.meting : id == r.verwachting ? WaterData.verwachting
                : id == r.astro ? WaterData.astronomisch : -1
            if series < 0 { continue }
            var pts = [(Int, Double)]()
            pts.reserveCapacity(rows.count)
            for row in rows where row.count >= 2 {
                guard let ts = row[0] as? String, let t = WaterData.parseIsoTime(ts),
                      let v = (row[1] as? NSNumber)?.doubleValue else { continue }
                pts.append((t, v * 100))  // m TAW -> cm TAW
            }
            pts.sort { $0.0 < $1.0 }
            Pegel.resample(pts, series: series, into: d, maxGap: series == WaterData.meting ? 3600 : 3 * 3600)
        }
        d.valid = true
        d.fullFetchAt = now
        log.notice("\(code, privacy: .public): \(data.count / 1024, privacy: .public) kB, \(Int(Date().timeIntervalSince(start) * 1000), privacy: .public) ms")
        return d
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 60
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        return URLSession(configuration: c)
    }()
}
