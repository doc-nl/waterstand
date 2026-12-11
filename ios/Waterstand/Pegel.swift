import Foundation
import os

/// Duitse meetpunten via PEGELONLINE van de Wasserstraßen- und Schifffahrtsverwaltung des Bundes
/// (WSV). Open data onder de licentie DL-DE Zero 2.0, zonder account of sleutel.
///
/// - Waterstand (W): stand op de peilschaal in cm, elke 15 minuten (aan de kust elke minuut).
/// - Verwachting (WV): bij ruim 40 meetpunten aan Rijn, Elbe, Oder en Donau, in stappen van
///   een of twee uur, 2 tot 8 dagen vooruit.
/// - Astronomisch getij en een verwachting voor de kust komen van het BSH (Bsh.swift).
///
/// De lijst met meetpunten wordt alleen opgehaald als Duitsland in de instellingen aan staat,
/// en daarna hooguit eens per week ververst (bewaard in Application Support).
enum Pegel {
    static let base = "https://www.pegelonline.wsv.de/webservices/rest-api/v2/"
    static let infoURL = URL(string: "https://www.pegelonline.wsv.de/webservice/ueberblick")!
    static let licenseURL = URL(string: "https://www.govdata.de/dl-de/zero-2-0")!
    /// Voorvoegsel van de meetpuntcode, gevolgd door het PEGELONLINE-nummer (bv. "de.2790020").
    static let prefix = "de."

    static let log = Logger(subsystem: "io.github.docnl.waterstand", category: "pegel")

    /// Lijst ouder dan dit wordt bij gelegenheid opnieuw opgehaald.
    static let listMaxAge: TimeInterval = 7 * 86400
    /// Meetpunten van deze WSV-diensten liggen aan zee of in getijwater: ook zonder verwachting
    /// volwaardig (net als de Nederlandse getijpunten), dus niet verstopt achter "alleen meting".
    static let kustDiensten: Set<String> = [
        "STANDORT TÖNNING", "STANDORT CUXHAVEN", "STANDORT EMDEN", "WILHELMSHAVEN", "BREMERHAVEN",
        "BREMEN", "STANDORT HAMBURG", "HAMBURG PORT AUTHORITY", "STANDORT BRUNSBÜTTEL",
        "STANDORT STRALSUND", "STANDORT LÜBECK", "STANDORT KIEL",
    ]
    /// Niet van de WSV zelf of buiten Duitsland: Nederlandse punten staan al bij Rijkswaterstaat.
    static let overslaan: Set<String> = ["RIJKSWATERSTAAT", "BUNDESAMT FÜR UMWELT CH", "VIA DONAU"]

    // MARK: - Meetpunten

    /// Bewaarde lijst (leeg tot de eerste keer ophalen).
    private(set) static var stations: [Stations.Station] = loadSaved()
    private(set) static var savedAt: Date? = savedDate()

    static var needsRefresh: Bool {
        guard let savedAt, !stations.isEmpty else { return true }
        return Date().timeIntervalSince(savedAt) > listMaxAge
    }

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("pegel-meetpunten.json")
    }

    /// Eigen compact formaat: [nummer, naam, lat, lon, vlaggen, water].
    private static func loadSaved() -> [Stations.Station] {
        guard let data = try? Data(contentsOf: fileURL),
              let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[Any]] else { return [] }
        return rows.compactMap { r in
            guard r.count >= 6, let nr = r[0] as? String, let naam = r[1] as? String,
                  let lat = (r[2] as? NSNumber)?.doubleValue, let lon = (r[3] as? NSNumber)?.doubleValue,
                  let flags = (r[4] as? NSNumber)?.intValue else { return nil }
            let water = (r[5] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return Stations.Station(prefix + nr, naam, lat, lon, flags | Bsh.flags(nr), nil, land: .de, water: water)
        }
    }

    private static func savedDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: fileURL.path))?[.modificationDate] as? Date
    }

    /// Haalt de lijst van PEGELONLINE: alle meetpunten met een waterstand (W) en de meetpunten
    /// met een verwachting (WV). Twee verzoeken, samen ongeveer 300 kB (gzip: veel minder).
    @MainActor
    static func refreshStations() async throws {
        async let all = getJSON("stations.json?timeseries=W")
        async let wv = getJSON("stations.json?timeseries=WV")
        guard let lijst = try await all as? [[String: Any]] else { throw Rws.RwsError(message: "PEGELONLINE: \(L("onleesbare lijst"))") }
        let metVerwachting = Set(((try? await wv) as? [[String: Any]] ?? []).compactMap { $0["number"] as? String })
        var rows = [[Any]]()
        var list = [Stations.Station]()
        for s in lijst {
            guard let nr = s["number"] as? String, nr.allSatisfy({ $0.isNumber }),
                  let lat = (s["latitude"] as? NSNumber)?.doubleValue,
                  let lon = (s["longitude"] as? NSNumber)?.doubleValue else { continue }
            let dienst = s["agency"] as? String ?? ""
            if overslaan.contains(dienst) { continue }
            let naam = mooi(s["longname"] as? String ?? s["shortname"] as? String ?? nr)
            let water = ((s["water"] as? [String: Any])?["longname"] as? String).map(mooi)
            var flags = 0
            if metVerwachting.contains(nr) { flags |= Stations.V }
            if kustDiensten.contains(dienst) { flags |= Stations.K }
            rows.append([nr, naam, lat, lon, flags, water ?? ""])
            list.append(Stations.Station(prefix + nr, naam, lat, lon, flags | Bsh.flags(nr), nil, land: .de,
                                         water: water))
        }
        guard list.count > 100 else { throw Rws.RwsError(message: "PEGELONLINE: \(L("maar {0} meetpunten", list.count))") }
        let fm = FileManager.default
        try? fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONSerialization.data(withJSONObject: rows) {
            try? data.write(to: fileURL, options: .atomic)
        }
        stations = list
        savedAt = Date()
        log.notice("\(list.count, privacy: .public) Duitse meetpunten, \(metVerwachting.count, privacy: .public) met verwachting")
    }

    /// "DUISBURG-RUHRORT" -> "Duisburg-Ruhrort", "HAMM UW" -> "Hamm UW", "FRANKFURT1 (ODER)" -> "Frankfurt1 (Oder)".
    static func mooi(_ s: String) -> String {
        let afkortingen: Set<String> = ["OP", "UP", "OW", "UW", "AP", "BP", "MPM", "DFH", "ABZ", "BHV", "WHV",
                                        "SHW", "ESK", "AK", "UF", "LT", "II", "III", "HW", "NW", "NOK", "MLK"]
        var out = ""
        var word = ""
        func flush() {
            if afkortingen.contains(word) || word.count <= 1 {
                out += word
            } else {
                out += String(word.prefix(1)) + word.dropFirst().lowercased()
            }
            word = ""
        }
        for ch in s.replacingOccurrences(of: "_", with: " ") {
            if ch.isLetter || ch.isNumber {
                word.append(ch)
            } else {
                flush()
                out.append(ch)
            }
        }
        flush()
        return out
    }

    // MARK: - Waterstanden

    static func number(_ code: String) -> String {
        code.hasPrefix(prefix) ? String(code.dropFirst(prefix.count)) : code
    }

    /// Meting (48 uur terug) en, als het meetpunt die heeft, de verwachting (tot 48 uur vooruit).
    /// Altijd alles: het zijn kleine antwoorden (gzip), behalve aan de kust met waarden per minuut.
    /// Aan de kust komen astronomisch getij en verwachting van het BSH (een half uur bewaard).
    static func fetchAll(_ code: String, now: Int) async throws -> WaterData {
        let d = WaterData(now: now)
        let nr = number(code)
        let span = "start=\(isoQuery(d.gridStart))&end=\(isoQuery(d.gridEnd))"
        let hasForecast = Stations.find(code)?.has(Stations.V) ?? false
        let start = Date()
        async let meting = getJSON("stations/\(nr)/W/measurements.json?\(span)")
        async let verwachting = forecast(nr, span, hasForecast && Bsh.items[nr]?.verwachting != true)
        async let bsh = Bsh.curve(nr)
        let m = try await meting
        let v = try? await verwachting
        resample(points(m), series: WaterData.meting, into: d, maxGap: 3600)
        if let v { resample(points(v), series: WaterData.verwachting, into: d, maxGap: 3 * 3600) }
        do {
            if let c = try await bsh {
                resample(c.getij, series: WaterData.astronomisch, into: d, maxGap: 3600)
                if v == nil { resample(c.verwachting, series: WaterData.verwachting, into: d, maxGap: 3600) }
            }
        } catch {
            Bsh.log.error("\(code, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
        d.valid = true
        d.fullFetchAt = now
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        log.notice("\(code, privacy: .public): \(ms, privacy: .public) ms")
        return d
    }

    private static func forecast(_ nr: String, _ span: String, _ has: Bool) async throws -> Any? {
        guard has else { return nil }
        return try await getJSON("stations/\(nr)/WV/measurements.json?\(span)", missingOK: true)
    }

    /// Tijden en waarden uit een antwoord [{timestamp, value}], op volgorde.
    static func points(_ json: Any?) -> [(Int, Double)] {
        guard let arr = json as? [[String: Any]] else { return [] }
        var r = [(Int, Double)]()
        r.reserveCapacity(arr.count)
        for p in arr {
            guard let ts = p["timestamp"] as? String, let t = WaterData.parseIsoTime(ts),
                  let v = (p["value"] as? NSNumber)?.doubleValue else { continue }
            r.append((t, v))
        }
        r.sort { $0.0 < $1.0 }
        return r
    }

    /// Zet een reeks met eigen tijdstappen (15 min, 1 min of 2 uur) op het raster van 10 minuten:
    /// op elk slot de lineair geïnterpoleerde waarde, behalve over gaten groter dan `maxGap`.
    static func resample(_ pts: [(Int, Double)], series: Int, into d: WaterData, maxGap: Int) {
        guard let first = pts.first, let last = pts.last else { return }
        var j = 0
        for slot in 0..<WaterData.gridSlots {
            let t = d.timeOf(slot)
            if t < first.0 { continue }
            if t > last.0 { break }
            while j + 1 < pts.count && pts[j + 1].0 <= t { j += 1 }
            let (t1, v1) = pts[j]
            if t1 == t {
                d.put(series, t, v1)
                continue
            }
            guard j + 1 < pts.count else { break }
            let (t2, v2) = pts[j + 1]
            if t2 - t1 > maxGap { continue }
            d.put(series, t, v1 + (v2 - v1) * Double(t - t1) / Double(t2 - t1))
        }
        // De laatste meting zelf, ook als die tussen twee slots valt
        if series == WaterData.meting { d.put(series, last.0, last.1) }
    }

    /// "2026-12-08T21:40:00.000Z": zo neemt PEGELONLINE het in de adresregel aan (zonder plusteken).
    static func isoQuery(_ t: Int) -> String {
        String(WaterData.formatIsoTime(t).prefix(23)) + "Z"
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 60
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    /// GET en JSON lezen. Met `missingOK` geeft HTTP 404 nil (meetpunt zonder die reeks).
    static func getJSON(_ path: String, missingOK: Bool = false) async throws -> Any? {
        guard let url = URL(string: base + path) else { throw Rws.RwsError(message: "PEGELONLINE: ongeldig adres") }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 && missingOK { return nil }
        if status != 200 { throw Rws.RwsError(message: "PEGELONLINE: HTTP \(status)") }
        if data.count > Rws.maxResponseBytes { throw Rws.RwsError(message: "PEGELONLINE: \(L("antwoord te groot"))") }
        guard let json = try? JSONSerialization.jsonObject(with: data) else {
            throw Rws.RwsError(message: "PEGELONLINE: \(L("onleesbaar antwoord"))")
        }
        return json
    }
}
