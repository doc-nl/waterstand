import Foundation

/// Watertemperatuur en rivierafvoer van Rijkswaterstaat, als extra bij de waterstand.
/// - Watertemperatuur (grootheid T): van het dichtstbijzijnde meetpunt dat die live meet.
///   De meeste waterstandmeetpunten meten zelf geen temperatuur.
/// - Afvoer (grootheid Q, m³/s): Rijn bij Lobith en Maas bij Megen, met de verwachting
///   van Rijkswaterstaat voor de komende twee dagen. Handig als achtergrond bij hoog water.
enum Extra {
    struct Place {
        let code: String, naam: String
        let lat: Double, lon: Double

        init(_ code: String, _ naam: String, _ lat: Double, _ lon: Double) {
            self.code = code
            self.naam = naam
            self.lat = lat
            self.lon = lon
        }
    }

    /// Verder weg dan dit tonen we geen watertemperatuur: dat zegt dan weinig over jouw water.
    static let maxTempKm = 40.0

    struct River {
        let label: String, plaats: String, code: String
    }

    static let rivers = [
        River(label: "Rijn", plaats: "Lobith", code: "lobith.bovenrijn.tolkamer"),
        River(label: "Maas", plaats: "Megen", code: "megen.maas"),
    ]

    struct Temp {
        let place: Place
        let km: Double
        let value: Double  // °C
        let time: Int
        /// Verschil met 24 uur eerder (°C), of nil als dat er niet is.
        let change24h: Double?
    }

    struct Flow {
        let river: River
        let value: Double  // m³/s, laatste meting
        let time: Int
        /// Verwachting over 24 uur, en de hoogste verwachting in de komende 48 uur met tijdstip.
        let in24h: Double?
        let peak: Double?
        let peakTime: Int?
    }

    struct Info {
        var temp: Temp?
        var flows: [Flow] = []
        var fetchedAt = 0
    }

    /// Dichtstbijzijnde meetpunten met watertemperatuur, binnen maxTempKm.
    static func tempPlaces(_ lat: Double, _ lon: Double) -> [(Place, Double)] {
        tempStations
            .map { ($0, km(lat, lon, $0.lat, $0.lon)) }
            .filter { $0.1 <= maxTempKm }
            .sorted { $0.1 < $1.1 }
    }

    static func km(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = 6371.0, rad = Double.pi / 180
        let x = (lon2 - lon1) * rad * cos((lat1 + lat2) / 2 * rad)
        let y = (lat2 - lat1) * rad
        return r * (x * x + y * y).squareRoot()
    }

    /// Haalt alles op. Fouten per onderdeel worden ingeslikt: dan ontbreekt dat stukje.
    static func fetch(lat: Double, lon: Double, now: Int) async -> Info {
        var d = Info(fetchedAt: now)
        // Probeer de dichtstbijzijnde drie meetpunten; sommige liggen tijdelijk stil.
        for (place, dist) in tempPlaces(lat, lon).prefix(3) {
            if let s = try? await series(place.code, "T", "oC", "meting", now - 26 * 3600, now),
               let last = s.last, now - last.0 <= 3 * 3600 {
                let before = s.last(where: { $0.0 <= last.0 - 24 * 3600 + 900 })
                let change = before.flatMap { last.0 - $0.0 >= 22 * 3600 ? last.1 - $0.1 : nil }
                d.temp = Temp(place: place, km: dist, value: last.1, time: last.0, change24h: change)
                break
            }
        }
        for river in rivers {
            guard let m = try? await series(river.code, "Q", "m3/s", "meting", now - 6 * 3600, now),
                  let last = m.last, now - last.0 <= 6 * 3600 else { continue }
            let v = (try? await series(river.code, "Q", "m3/s", "verwachting", now, now + 49 * 3600)) ?? []
            let in24 = v.min(by: { abs($0.0 - (now + 86400)) < abs($1.0 - (now + 86400)) })
            let peak = v.max(by: { $0.1 < $1.1 })
            d.flows.append(Flow(river: river, value: last.1, time: last.0,
                                in24h: in24.flatMap { abs($0.0 - (now + 86400)) <= 3 * 3600 ? $0.1 : nil },
                                peak: peak?.1, peakTime: peak?.0))
        }
        return d
    }

    /// Eén reeks als (tijd, waarde), oplopend in tijd. Levert Rijkswaterstaat meerdere reeksen
    /// voor hetzelfde meetpunt (bijvoorbeeld temperatuur op verschillende diepten), dan kiest
    /// `parse` de minst diepe die niet erg verouderd is.
    static func series(_ code: String, _ grootheid: String, _ eenheid: String, _ proces: String,
                       _ from: Int, _ to: Int) async throws -> [(Int, Double)] {
        var req = URLRequest(url: Rws.urlWaarnemingen)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = requestBody(code, grootheid, eenheid, proces, from, to)
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 204 { return [] }
        if status != 200 { throw Rws.RwsError(message: "\(grootheid): HTTP \(status)") }
        return parse(data)
    }

    static func requestBody(_ code: String, _ grootheid: String, _ eenheid: String, _ proces: String,
                            _ from: Int, _ to: Int) -> Data {
        let body: [String: Any] = [
            "Locatie": ["Code": code],
            "AquoPlusWaarnemingMetadata": [
                "AquoMetadata": [
                    "Compartiment": ["Code": "OW"],
                    "Grootheid": ["Code": grootheid],
                    "Eenheid": ["Code": eenheid],
                    "ProcesType": proces,
                ],
            ],
            "Periode": [
                "Begindatumtijd": WaterData.formatIsoTime(from),
                "Einddatumtijd": WaterData.formatIsoTime(to),
            ],
        ]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }

    /// Een reeks mag zoveel ouder zijn dan de nieuwste reeks van hetzelfde meetpunt en toch
    /// gekozen worden omdat hij minder diep meet.
    static let maxDepthLagSeconds = 3 * 3600

    /// Kiest uit de reeksen in een antwoord de minst diepe opname (Bemonsteringshoogte het dichtst
    /// bij 0), tenzij die meer dan drie uur achterloopt op de nieuwste reeks; dan de minst diepe
    /// van de reeksen die wel bij zijn. Onbekende hoogte (-999999999) telt als diepst.
    static func parse(_ payload: Data) -> [(Int, Double)] {
        guard let doc = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any],
              let lijst = doc["WaarnemingenLijst"] as? [[String: Any]] else { return [] }
        var all: [(depth: Double, s: [(Int, Double)])] = []
        for w in lijst {
            guard let metingen = w["MetingenLijst"] as? [[String: Any]] else { continue }
            var s: [(Int, Double)] = []
            var depth = Double.infinity
            for m in metingen {
                if depth.isInfinite, let meta = m["WaarnemingMetadata"] as? [String: Any],
                   let h = meta["Bemonsteringshoogte"] as? String, let d = Double(h), abs(d) < 9e8 {
                    depth = abs(d)
                }
                guard let mw = m["Meetwaarde"] as? [String: Any],
                      let num = mw["Waarde_Numeriek"] as? NSNumber,
                      let tijd = m["Tijdstip"] as? String,
                      let t = WaterData.parseIsoTime(tijd) else { continue }
                let v = num.doubleValue
                if v > 9e8 || v < -9e8 { continue }  // 999999999 = geen waarde
                s.append((t, v))
            }
            s.sort { $0.0 < $1.0 }
            if !s.isEmpty { all.append((depth, s)) }
        }
        guard let newest = all.map({ $0.s.last!.0 }).max() else { return [] }
        let fresh = all.filter { newest - $0.s.last!.0 <= maxDepthLagSeconds }
        // Minst diep eerst; bij gelijke diepte de nieuwste
        let pick = fresh.min { a, b in
            a.depth != b.depth ? a.depth < b.depth : a.s.last!.0 > b.s.last!.0
        }
        return pick?.s ?? []
    }

    // MARK: - Opmaak

    /// "6,2 °C"
    static func celsius(_ v: Double) -> String {
        String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",").replacingOccurrences(of: "-", with: Format.minus) + " °C"
    }

    /// "1.110 m³/s" (afgerond, met punt voor duizendtallen)
    static func flow(_ v: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "nl_NL")
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return (f.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v))") + " m³/s"
    }

    /// Pijl voor de verwachte verandering: stijgend, dalend of gelijk (binnen 5 %).
    static func arrow(_ now: Double, _ later: Double?) -> String {
        guard let later, now > 0 else { return "" }
        let r = (later - now) / now
        return r > 0.05 ? "\u{2197}" : r < -0.05 ? "\u{2198}" : "\u{2192}"
    }
}
