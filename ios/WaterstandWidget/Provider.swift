import CoreLocation
import Foundation
import WidgetKit

/// Eén moment van een widget: de gegevens van het meetpunt en het tijdstip waarop de widget
/// getoond wordt (de grafiek schuift mee met dat tijdstip).
struct WaterEntry: TimelineEntry {
    let date: Date
    let station: Stations.Station?
    let auto: Bool
    let data: WaterData?
    let melding: String?
    let venster: Venster

    var now: Int { Int(date.timeIntervalSince1970) }

    /// Tik opent de app; bij een vast meetpunt meteen bij dat meetpunt.
    var openURL: URL? {
        guard !auto, let code = station?.code else { return URL(string: "waterstand://open") }
        return URL(string: "waterstand://meetpunt/\(code)")
    }

    /// Voorbeeld in de widgetgalerij: Dordrecht met een berekend getij, zonder netwerk.
    static func voorbeeld(_ venster: Venster) -> WaterEntry {
        let now = Int(Date().timeIntervalSince1970)
        let d = WaterData(now: now)
        for i in 0..<WaterData.gridSlots {
            let t = d.timeOf(i)
            let h = Double(t - now) / 3600
            let v = 37 + 49 * cos((h - 1.8) / 12.42 * 2 * .pi) + 6 * cos((h - 1.8) / 6.21 * 2 * .pi)
            d.put(WaterData.astronomisch, t, v - 8)
            if t >= now - 1800 { d.put(WaterData.verwachting, t, v) }
            if t <= now - 300 { d.put(WaterData.meting, t, v + 2 * sin(h * 3)) }
        }
        d.valid = true
        return WaterEntry(date: Date(), station: Stations.find("dordrecht.oudemaas.benedenmerwede") ?? Stations.all.first,
                          auto: false, data: d, melding: nil, venster: venster)
    }
}

struct WaterProvider<Intent: WaterIntent>: AppIntentTimelineProvider {
    /// Rijkswaterstaat meet elke 10 minuten; iOS bepaalt zelf hoe vaak een widget echt ververst.
    static var verversSeconden: TimeInterval { 15 * 60 }

    func placeholder(in context: Context) -> WaterEntry {
        Taal.pasToeInWidget()
        return .voorbeeld(Venster())
    }

    func snapshot(for configuration: Intent, in context: Context) async -> WaterEntry {
        Taal.pasToeInWidget()
        if context.isPreview { return .voorbeeld(configuration.venster) }
        return await laad(configuration)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<WaterEntry> {
        Taal.pasToeInWidget()  // de taal kan gewisseld zijn terwijl de widget in het geheugen bleef
        let eerste = await laad(configuration)
        // Tot de volgende verversing schuift de grafiek elke 5 minuten mee.
        let entries = (0..<24).map { i in
            WaterEntry(date: eerste.date.addingTimeInterval(TimeInterval(i * 300)), station: eerste.station,
                       auto: eerste.auto, data: eerste.data, melding: eerste.melding, venster: eerste.venster)
        }
        let volgende = eerste.data == nil ? 5 * 60 : Self.verversSeconden
        return Timeline(entries: entries, policy: .after(eerste.date.addingTimeInterval(volgende)))
    }

    private func laad(_ config: Intent) async -> WaterEntry {
        let code = config.meetpuntCode
        let venster = config.venster
        let auto = code.isEmpty
        var lat = Double.nan, lon = Double.nan
        var station: Stations.Station?
        if auto {
            if let loc = await WidgetLocatie.huidige() {
                lat = loc.coordinate.latitude
                lon = loc.coordinate.longitude
                station = Stations.nearest(lat, lon)
            }
        } else {
            station = Stations.find(code)
        }
        guard let st = station else {
            let tekst = auto ? L("Geen locatie. Open de app, of kies een meetpunt bij Wijzig widget.")
                             : L("Meetpunt onbekend. Kies een ander meetpunt.")
            return WaterEntry(date: Date(), station: nil, auto: auto, data: nil, melding: tekst, venster: venster)
        }
        let now = Int(Date().timeIntervalSince1970)
        do {
            let r: Rws.Result
            let bekend = Cache.load(st.code, now: now)
            if let prev = bekend, Rws.canUpdate(prev, now: now) {
                r = Rws.Result(station: st, data: try await Rws.update(st.code, prev: prev, now: now))
            } else {
                r = try await Rws.fetchWithFallback(st, auto: auto, lat: lat, lon: lon, now: now, bekend: bekend)
            }
            WidgetCache.bewaar(r.data, code: r.station.code)
            return WaterEntry(date: Date(), station: r.station, auto: auto, data: r.data, melding: nil, venster: venster)
        } catch {
            // Geen verbinding: laat de laatst bekende gegevens zien als die er zijn
            if let oud = Cache.load(st.code, now: now) {
                return WaterEntry(date: Date(), station: st, auto: auto, data: oud, melding: nil, venster: venster)
            }
            return WaterEntry(date: Date(), station: st, auto: auto, data: nil, melding: L("Geen verbinding"), venster: venster)
        }
    }
}

/// Cache van de widget: zelfde formaat als de app, maar direct schrijven (de widget kan meteen
/// na het ophalen stoppen, dus niet op de achtergrond zoals `Cache.save`).
enum WidgetCache {
    static func bewaar(_ d: WaterData, code: String) {
        guard let name = Cache.fileName(code) else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: Cache.directory, withIntermediateDirectories: true)
        let enc = PropertyListEncoder()
        enc.outputFormat = .binary
        guard let data = try? enc.encode(Cache.snapshot(d, code: code)) else { return }
        try? data.write(to: Cache.directory.appendingPathComponent(name), options: .atomic)
        Cache.prune()
    }
}

/// Locatie voor een widget met automatisch meetpunt. Werkt als de app toestemming heeft voor
/// locatie; de widget vraagt zelf niets.
enum WidgetLocatie {
    static func huidige() async -> CLLocation? {
        let m = CLLocationManager()
        if let l = m.location, -l.timestamp.timeIntervalSinceNow < 6 * 3600 { return l }
        guard m.isAuthorizedForWidgetUpdates else { return m.location }
        // Even op een verse plaatsbepaling wachten, hooguit 8 seconden
        return await withTaskGroup(of: CLLocation?.self) { group in
            group.addTask {
                do {
                    for try await u in CLLocationUpdate.liveUpdates() {
                        if let l = u.location { return l }
                    }
                } catch {}
                return nil
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? m.location
        }
    }
}
