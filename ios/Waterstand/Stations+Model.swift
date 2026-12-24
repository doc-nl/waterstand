import Foundation

/// Meetpunten. Nederland (Rijkswaterstaat) staat in Stations.swift (gegenereerd), Duitsland
/// (PEGELONLINE) wordt opgehaald en bewaard door Pegel.swift, België (HIC) staat in Hic.swift. `all` bevat alleen de landen die
/// in de instellingen aan staan.
enum Stations {
    enum Land: String, CaseIterable {
        case nl, de, be

        var naam: String {
            switch self {
            case .nl: return L("Nederland")
            case .de: return L("Duitsland")
            case .be: return L("België")
            }
        }

        /// Naam van de bron in foutmeldingen en onder de legenda.
        var bron: String {
            switch self {
            case .nl: return "Rijkswaterstaat"
            case .de: return "PEGELONLINE"
            case .be: return "HIC"
            }
        }

        /// Standaard aan? Alleen Nederland.
        var standaard: Bool { self == .nl }
        var key: String { "land_\(rawValue)" }
    }

    /// Levert een verwachting.
    static let V = 1
    /// Levert een astronomisch getij.
    static let A = 2
    /// Getijstation volgens de catalogus: ontbreekt het astronomisch getij even, dan mag dat van een buur komen.
    static let T = 4
    /// Aan zee of in getijwater zonder verwachting (Duitse kust): telt toch als volwaardig meetpunt.
    static let K = 8
    /// Hoogte t.o.v. gemiddeld zeeniveau (MSL) in plaats van NAP: de platforms op de Noordzee,
    /// waar NAP niet doorloopt. Rijkswaterstaat levert daar meting en astronomisch getij in MSL.
    static let M = 16

    final class Station: Identifiable, Equatable {
        let code: String, naam: String
        let lat: Double, lon: Double
        let flags: Int
        let land: Land
        /// Water (rivier, kanaal) als extra regel in lijst en kaart, of nil.
        let water: String?
        /// Grenzen van Waterinfo (licht verhoogd, verhoogd, hoogwater, extreem; 0 = geen), of nil.
        let grenzen: [Int]?

        var id: String { code }

        init(_ code: String, _ naam: String, _ lat: Double, _ lon: Double, _ flags: Int, _ grenzen: [Int]?,
             land: Land = .nl, water: String? = nil) {
            self.code = code
            self.naam = naam
            self.lat = lat
            self.lon = lon
            self.flags = flags
            self.grenzen = grenzen?.count == 4 ? grenzen : nil
            self.land = land
            self.water = water
        }

        /// Eenheid naast het grote getal: NAP in Nederland, in Duitsland de stand op de peilschaal
        /// (zoals PEGELONLINE en de Duitse scheepvaart die geven, bijvoorbeeld "Pegel Kaub").
        /// In België cm TAW (Tweede Algemene Waterpassing, zoals het HIC ze geeft).
        var eenheid: String {
            switch land {
            case .nl: return has(M) ? "cm MSL" : "cm NAP"
            case .de: return L("cm pegel")
            case .be: return "cm TAW"
            }
        }

        func has(_ flag: Int) -> Bool { flags & flag != 0 }

        /// Hoedanigheid bij Rijkswaterstaat: NAP, of MSL op de Noordzee.
        var hoedanigheid: String { has(M) ? "MSL" : "NAP" }

        /// Meer dan alleen een meting: geschikt als automatisch gekozen meetpunt.
        var full: Bool { flags & (V | A | K) != 0 }

        static func == (a: Station, b: Station) -> Bool { a === b }
    }

    static func s(_ code: String, _ naam: String, _ lat: Double, _ lon: Double, _ flags: Int,
                  _ grenzen: [Int]? = nil) -> Station {
        Station(code, naam, lat, lon, flags, grenzen)
    }

    /// Meetpunten van de landen die aan staan (minstens een).
    private(set) static var all: [Station] = nl

    /// Opnieuw samenstellen na een andere landkeuze of een nieuwe Duitse lijst.
    static func refreshActive(_ defaults: UserDefaults = .standard) {
        var l = [Station]()
        if enabled(.nl, defaults) { l += nl }
        if enabled(.de, defaults) { l += Pegel.stations }
        if enabled(.be, defaults) { l += Hic.stations }
        all = l.isEmpty ? nl : l
    }

    static func enabled(_ land: Land, _ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: land.key) as? Bool ?? land.standaard
    }

    /// Zoekt in alle landen, ook die uit staan: een vast gekozen meetpunt blijft zo vindbaar.
    static func find(_ code: String?) -> Station? {
        guard let code, !code.isEmpty else { return nil }
        if code.hasPrefix(Pegel.prefix) { return Pegel.stations.first { $0.code == code } }
        if code.hasPrefix(Hic.prefix) { return Hic.stations.first { $0.code == code } }
        return nl.first { $0.code == code }
    }

    /// Afstand hemelsbreed in km.
    static func distanceKm(_ lat: Double, _ lon: Double, _ st: Station) -> Double {
        let R = 6371.0, r = Double.pi / 180
        let dLat = (st.lat - lat) * r, dLon = (st.lon - lon) * r
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat * r) * cos(st.lat * r) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * R * atan2(sqrt(a), sqrt(1 - a))
    }

    /// Alle meetpunten, de dichtstbijzijnde eerst.
    static func byDistance(_ lat: Double, _ lon: Double) -> [Station] {
        all.map { ($0, distanceKm(lat, lon, $0)) }.sorted { $0.1 < $1.1 }.map { $0.0 }
    }

    /// Dichtstbijzijnde meetpunt voor de automatische keuze. Zonder kale meetpunten (alleen
    /// meting) altijd een meetpunt met verwachting of astronomisch getij; met kale meetpunten
    /// mag een kaal meetpunt het worden als het minstens 5 km dichterbij ligt.
    static func nearest(_ lat: Double, _ lon: Double, includeBare: Bool = false) -> Station? {
        var full: Station?, any: Station?
        var fullDist = Double.greatestFiniteMagnitude, anyDist = Double.greatestFiniteMagnitude
        for s in all {
            let d = distanceKm(lat, lon, s)
            if d < anyDist { anyDist = d; any = s }
            if s.full && d < fullDist { fullDist = d; full = s }
        }
        if !includeBare { return full }
        if let full, fullDist - anyDist < 5 { return full }
        return any
    }
}
