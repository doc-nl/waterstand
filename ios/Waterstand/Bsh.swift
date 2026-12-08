import Foundation
import os

/// Getij en verwachting voor de Duitse kust van het Bundesamt für Seeschifffahrt und
/// Hydrographie (BSH), WaterLevelForecast-API. Vrij te gebruiken onder CC BY 4.0, zonder
/// account of sleutel. Per meetpunt een curve in stappen van 10 minuten vanaf vandaag 9:00:
///
/// - `tidal_prediction`: astronomisch getij (Noordzee, Elbe, Weser, Ems), ongeveer 6 dagen vooruit.
/// - `automated_curve_forecast`: verwachting (Noordzee en Oostzee), 2 à 3 dagen vooruit.
///
/// Hoogten in cm ten opzichte van het peilschaalnul, net als PEGELONLINE. De meetpunten worden
/// gekoppeld via het PEGELONLINE-nummer (`operator_gauge_id`). Het astronomisch getij begint
/// vandaag om 9:00: van eerder staat het niet in de API.
enum Bsh {
    static let base = "https://gdi.bsh.de/ldproxy/rest/services/WaterLevelForecast/collections/waterlevelforecastdata/items/"
    static let infoURL = URL(string: "https://gdi.bsh.de/ldproxy/rest/services/WaterLevelForecast/collections")!
    static let bron = "Bundesamt für Seeschifffahrt und Hydrographie (BSH)"

    static let log = Logger(subsystem: "io.github.docnl.waterstand", category: "bsh")

    struct Item {
        let id: String
        let getij: Bool
        let verwachting: Bool
        init(_ id: String, getij: Bool, verwachting: Bool) {
            self.id = id
            self.getij = getij
            self.verwachting = verwachting
        }
    }

    /// PEGELONLINE-nummer -> BSH-meetpunt. Opgezocht op 8 dec 2026 (136 meetpunten in de API;
    /// hier alleen die met een PEGELONLINE-nummer en met getij of verwachting).
    static let items: [String: Item] = [
        "9460040": Item("alte_weser_leuchtturm", getij: true, verwachting: true),
        "9650024": Item("althagen", getij: false, verwachting: true),
        "9650040": Item("barhoeft", getij: false, verwachting: true),
        "9650030": Item("barth", getij: false, verwachting: true),
        "5980060": Item("belum", getij: true, verwachting: true),
        "9340020": Item("borkum_fischerbalje", getij: true, verwachting: true),
        "4970020": Item("brake", getij: true, verwachting: true),
        "4910060": Item("bremen_oslebshausen", getij: true, verwachting: true),
        "4910050": Item("bremen_wilhelm-kaisen-bruecke", getij: true, verwachting: true),
        "4990010": Item("bremerhaven_alter_leuchtturm", getij: true, verwachting: true),
        "5970050": Item("brokdorf", getij: true, verwachting: true),
        "5970094": Item("brunsbuettel_ost", getij: true, verwachting: true),
        "9510095": Item("buesum_schleuse", getij: true, verwachting: true),
        "5990020": Item("cuxhaven_steubenhoeft", getij: true, verwachting: true),
        "9570040": Item("dagebuell", getij: true, verwachting: true),
        "114629": Item("dahme-seebruecke", getij: false, verwachting: true),
        "9460020": Item("dwarsgat", getij: true, verwachting: true),
        "9610045": Item("eckernfoerde", getij: false, verwachting: true),
        "9530010": Item("eider-sperrwerk_aussenpegel", getij: true, verwachting: true),
        "4970010": Item("elsfleth", getij: true, verwachting: true),
        "4960080": Item("elsfleth_ohrt", getij: true, verwachting: true),
        "3970010": Item("emden_grosse_seeschleuse", getij: true, verwachting: true),
        "9610010": Item("flensburg", getij: false, verwachting: true),
        "114528": Item("fuesing", getij: false, verwachting: true),
        "5930062": Item("geesthacht_wehr_unterpegel", getij: true, verwachting: true),
        "5970035": Item("glueckstadt", getij: true, verwachting: true),
        "9690078": Item("greifswalder-oie", getij: false, verwachting: true),
        "9650073": Item("greifswald-wieck", getij: false, verwachting: true),
        "5952050": Item("hamburg_st-pauli", getij: true, verwachting: true),
        "5930090": Item("hamburg_zollenspieker", getij: true, verwachting: true),
        "9610070": Item("heiligenhafen", getij: false, verwachting: true),
        "9510070": Item("helgoland_binnenhafen", getij: true, verwachting: true),
        "9570050": Item("hoernum_hafen", getij: true, verwachting: true),
        "110006": Item("hooge_anleger", getij: true, verwachting: true),
        "9430020": Item("hooksielplate", getij: true, verwachting: true),
        "9530020": Item("husum_schleuse", getij: true, verwachting: true),
        "9610020": Item("kalkgrund", getij: false, verwachting: true),
        "9610035": Item("kappeln", getij: false, verwachting: true),
        "9690085": Item("karlshagen", getij: false, verwachting: true),
        "9690084": Item("karnin", getij: false, verwachting: true),
        "9610066": Item("kiel-holtenau", getij: false, verwachting: true),
        "9610050": Item("kiel-leuchtturm", getij: false, verwachting: true),
        "9670050": Item("kloster", getij: false, verwachting: true),
        "9690093": Item("koserow", getij: false, verwachting: true),
        "9610015": Item("langballigau", getij: false, verwachting: true),
        "9670063": Item("lauterbach", getij: false, verwachting: true),
        "3910010": Item("leerort", getij: true, verwachting: true),
        "9570070": Item("list_hafen", getij: true, verwachting: true),
        "9620090": Item("luebeck", getij: false, verwachting: true),
        "9610075": Item("marienleuchte", getij: false, verwachting: true),
        "9670046": Item("neuendorf", getij: false, verwachting: true),
        "9610080": Item("neustadt", getij: false, verwachting: true),
        "9360010": Item("norderney_riffgat", getij: true, verwachting: true),
        "4960030": Item("oldenburg_drielake", getij: true, verwachting: true),
        "3790010": Item("papenburg", getij: true, verwachting: true),
        "9650027": Item("prerow", getij: false, verwachting: true),
        "4970030": Item("rechtenfleth", getij: true, verwachting: true),
        "9640018": Item("rostock", getij: false, verwachting: true),
        "9690077": Item("ruden", getij: false, verwachting: true),
        "9670065": Item("sassnitz", getij: false, verwachting: true),
        "9510063": Item("scharhoernriff_bake_a", getij: true, verwachting: false),
        "9610025": Item("schleimuende", getij: false, verwachting: true),
        "9610040": Item("schleswig", getij: false, verwachting: true),
        "5950090": Item("schulau", getij: true, verwachting: true),
        "5970013": Item("stadersand", getij: true, verwachting: true),
        "9650070": Item("stahlbrode", getij: false, verwachting: true),
        "9650043": Item("stralsund", getij: false, verwachting: true),
        "9670067": Item("thiessow", getij: false, verwachting: true),
        "9630007": Item("timmendorf-poel", getij: false, verwachting: true),
        "9620085": Item("travemuende", getij: false, verwachting: true),
        "9690088": Item("ueckermuende", getij: false, verwachting: true),
        "9420030": Item("wangerooge_nord", getij: true, verwachting: true),
        "9640015": Item("warnemuende", getij: false, verwachting: true),
        "9440020": Item("wilhelmshaven_alter_vorhafen", getij: true, verwachting: true),
        "9630008": Item("wismar", getij: false, verwachting: true),
        "9570010": Item("wittduen_hafen", getij: true, verwachting: true),
        "9670055": Item("wittower-faehre", getij: false, verwachting: true),
        "9650080": Item("wolgast", getij: false, verwachting: true),
    ]

    /// Extra vlaggen voor een Duits meetpunt: A met getij, V met verwachting.
    static func flags(_ nr: String) -> Int {
        guard let i = items[nr] else { return 0 }
        return (i.getij ? Stations.A : 0) | (i.verwachting ? Stations.V : 0)
    }

    struct Curve {
        var getij = [(Int, Double)]()
        var verwachting = [(Int, Double)]()
    }

    /// Het BSH ververst de verwachting een paar keer per dag: een half uur bewaren is genoeg.
    private static var cache = [String: (at: Date, curve: Curve)]()
    private static let cacheLock = NSLock()
    static let cacheAge: TimeInterval = 30 * 60

    /// Curve van een meetpunt, of nil als het BSH dat meetpunt niet heeft.
    static func curve(_ nr: String) async throws -> Curve? {
        guard let item = items[nr] else { return nil }
        cacheLock.lock()
        let hit = cache[item.id]
        cacheLock.unlock()
        if let hit, Date().timeIntervalSince(hit.at) < cacheAge { return hit.curve }

        guard let url = URL(string: base + item.id + "?f=json") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let start = Date()
        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 { throw Rws.RwsError(message: "BSH: HTTP \(status)") }
        if data.count > Rws.maxResponseBytes { throw Rws.RwsError(message: "BSH: antwoord te groot") }
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let props = json["properties"] as? [String: Any],
              let rows = props["curve"] as? [[String: Any]] else {
            throw Rws.RwsError(message: "BSH: onleesbaar antwoord")
        }
        var c = Curve()
        for r in rows {
            // "2026-12-08 09:00:00+01:00": spatie in plaats van T
            guard var ts = r["timestamp"] as? String, ts.count > 10 else { continue }
            let i = ts.index(ts.startIndex, offsetBy: 10)
            ts.replaceSubrange(i...i, with: "T")
            guard let t = WaterData.parseIsoTime(ts) else { continue }
            if let v = number(r["tidal_prediction"]) { c.getij.append((t, v)) }
            if let v = number(r["automated_curve_forecast"]) { c.verwachting.append((t, v)) }
        }
        c.getij.sort { $0.0 < $1.0 }
        c.verwachting.sort { $0.0 < $1.0 }
        cacheLock.lock()
        cache[item.id] = (Date(), c)
        cacheLock.unlock()
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        log.notice("\(item.id, privacy: .public): \(data.count / 1024, privacy: .public) kB, \(ms, privacy: .public) ms")
        return c
    }

    /// Waarden komen als tekst ("509"), soms als getal.
    private static func number(_ v: Any?) -> Double? {
        if let s = v as? String { return Double(s) }
        return (v as? NSNumber)?.doubleValue
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 60
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        return URLSession(configuration: c)
    }()
}
