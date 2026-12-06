import Foundation

/// Meetpunten van Rijkswaterstaat; de lijst zelf staat in Stations.swift (gegenereerd).
enum Stations {
    /// Levert een verwachting.
    static let V = 1
    /// Levert een astronomisch getij.
    static let A = 2
    /// Getijstation volgens de catalogus: ontbreekt het astronomisch getij even, dan mag dat van een buur komen.
    static let T = 4

    final class Station: Identifiable, Equatable {
        let code: String, naam: String
        let lat: Double, lon: Double
        let flags: Int
        /// Grenzen van Waterinfo (licht verhoogd, verhoogd, hoogwater, extreem; 0 = geen), of nil.
        let grenzen: [Int]?

        var id: String { code }

        init(_ code: String, _ naam: String, _ lat: Double, _ lon: Double, _ flags: Int, _ grenzen: [Int]?) {
            self.code = code
            self.naam = naam
            self.lat = lat
            self.lon = lon
            self.flags = flags
            self.grenzen = grenzen?.count == 4 ? grenzen : nil
        }

        func has(_ flag: Int) -> Bool { flags & flag != 0 }

        /// Meer dan alleen een meting: geschikt als automatisch gekozen meetpunt.
        var full: Bool { flags & (V | A) != 0 }

        static func == (a: Station, b: Station) -> Bool { a === b }
    }

    static func s(_ code: String, _ naam: String, _ lat: Double, _ lon: Double, _ flags: Int,
                  _ grenzen: [Int]? = nil) -> Station {
        Station(code, naam, lat, lon, flags, grenzen)
    }

    static func find(_ code: String?) -> Station? {
        guard let code else { return nil }
        return all.first { $0.code == code }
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
