import Foundation

/// Laatst opgehaalde gegevens per meetpunt op schijf, zodat de grafiek bij het starten van de app
/// of bij vegen naar een ander meetpunt meteen staat; daarna wordt alleen het nieuwe stuk opgehaald.
/// Alleen getallen (geen ruwe antwoorden), in de eigen Caches-map van de app. Een beschadigd of
/// onbekend bestand wordt stil weggegooid. Geen SwiftUI/UIKit, zodat het ook op de pc te testen is.
enum Cache {
    /// Ouder dan dit wordt niet meer getoond.
    static let maxAgeSeconds = 24 * 3600
    /// Zoveel meetpunten worden bewaard; de oudste gaan eruit.
    static let maxFiles = 30
    static let formatVersion = 1

    /// Wat er op schijf staat. Een struct met alleen waarden, dus veilig naar een andere thread.
    struct Snapshot: Codable, Sendable {
        var version = Cache.formatVersion
        var code: String
        var astroFrom: String?
        var gridStart: Int
        var fetchedAt: Int
        var fullFetchAt: Int
        var slotSeconds = WaterData.slotSeconds
        var gridSlots = WaterData.gridSlots
        /// Per reeks alle slots; Int32.min = geen waarde.
        var values: [[Int32]]
    }

    static func snapshot(_ d: WaterData, code: String) -> Snapshot {
        Snapshot(code: code, astroFrom: d.astroFrom?.code, gridStart: d.gridStart, fetchedAt: d.fetchedAt,
                 fullFetchAt: d.fullFetchAt,
                 values: d.values.map { s in s.map { $0 == WaterData.noValue ? Int32.min : Int32(clamping: $0) } })
    }

    /// Zet een snapshot terug op een raster rond `now`; nil als het niet past of te oud is.
    static func restore(_ s: Snapshot, now: Int) -> WaterData? {
        guard s.version == formatVersion, s.slotSeconds == WaterData.slotSeconds, s.gridSlots == WaterData.gridSlots,
              s.values.count == WaterData.seriesCount, s.values.allSatisfy({ $0.count == WaterData.gridSlots }),
              s.gridStart % WaterData.slotSeconds == 0,
              now - s.fetchedAt < maxAgeSeconds, s.fetchedAt <= now + 600 else { return nil }
        let old = WaterData(now: s.gridStart + WaterData.nowSlot * WaterData.slotSeconds)
        for series in 0..<WaterData.seriesCount {
            for (i, v) in s.values[series].enumerated() where v != Int32.min {
                old.put(series, old.timeOf(i), Double(v))
            }
        }
        guard old.hasSeries(WaterData.meting) || old.hasSeries(WaterData.verwachting) else { return nil }
        old.astroFrom = Stations.find(s.astroFrom)
        old.fullFetchAt = s.fullFetchAt
        old.valid = true
        return WaterData.rebase(old, now: now)
    }

    // MARK: - Bestanden

    static let directory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("waterdata", isDirectory: true)
    }()

    /// Bestandsnaam voor een meetpuntcode; nil bij een code met vreemde tekens.
    static func fileName(_ code: String) -> String? {
        let ok = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_")
        guard !code.isEmpty, code.count <= 100, !code.hasPrefix("."),
              code.unicodeScalars.allSatisfy({ ok.contains($0) }) else { return nil }
        return code + ".plist"
    }

    static func load(_ code: String, now: Int) -> WaterData? {
        guard let name = fileName(code) else { return nil }
        let url = directory.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let s = try? PropertyListDecoder().decode(Snapshot.self, from: data), s.code == code,
              let d = restore(s, now: now) else {
            try? FileManager.default.removeItem(at: url)  // beschadigd, oud of ander formaat
            return nil
        }
        return d
    }

    /// Schrijft op de achtergrond; maak de snapshot op de hoofdthread.
    static func save(_ s: Snapshot) {
        guard let name = fileName(s.code) else { return }
        write(s, to: directory, name: name)
    }

    /// Schrijft meteen (voor de achtergrondtaak van de meldingen, die direct daarna kan stoppen).
    static func saveNow(_ s: Snapshot) {
        guard let name = fileName(s.code) else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let enc = PropertyListEncoder()
        enc.outputFormat = .binary
        guard let data = try? enc.encode(s) else { return }
        try? data.write(to: directory.appendingPathComponent(name), options: .atomic)
        prune(directory)
    }

    /// Codeert binair en schrijft atomair op de achtergrond; daarna opruimen.
    private static func write<T: Encodable & Sendable>(_ value: T, to dir: URL, name: String) {
        Task.detached(priority: .utility) {
            let fm = FileManager.default
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let enc = PropertyListEncoder()
            enc.outputFormat = .binary
            guard let data = try? enc.encode(value) else { return }
            try? data.write(to: dir.appendingPathComponent(name), options: .atomic)
            prune(dir)
        }
    }

    // MARK: - Watertemperatuur en afvoer

    /// Zo oud mag de regel met temperatuur en afvoer uit de cache zijn (die verandert langzaam).
    static let extraMaxAgeSeconds = 6 * 3600

    struct ExtraSnapshot: Codable, Sendable {
        var version = Cache.formatVersion
        var code: String
        var info: Extra.Info
    }

    static let extraDirectory: URL = directory.deletingLastPathComponent()
        .appendingPathComponent("waterextra", isDirectory: true)

    /// Temperatuur en afvoer bij een meetpunt, als ze er zijn en niet te oud.
    static func loadExtra(_ code: String, now: Int) -> Extra.Info? {
        guard let name = fileName(code) else { return nil }
        let url = extraDirectory.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let s = try? PropertyListDecoder().decode(ExtraSnapshot.self, from: data),
              let info = restoreExtra(s, code: code, now: now) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return info
    }

    /// Controle van een gelezen ExtraSnapshot; apart, zodat het zonder schijf te testen is.
    static func restoreExtra(_ s: ExtraSnapshot, code: String, now: Int) -> Extra.Info? {
        guard s.version == formatVersion, s.code == code,
              now - s.info.fetchedAt < extraMaxAgeSeconds, s.info.fetchedAt <= now + 600 else { return nil }
        return s.info
    }

    static func saveExtra(_ info: Extra.Info, code: String) {
        guard let name = fileName(code) else { return }
        write(ExtraSnapshot(code: code, info: info), to: extraDirectory, name: name)
    }

    /// Houdt alleen de `maxFiles` meest recente bestanden in een map.
    static func prune(_ dir: URL = directory) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]),
              files.count > maxFiles else { return }
        let sorted = files.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
        for f in sorted.dropFirst(maxFiles) { try? fm.removeItem(at: f) }
    }
}
