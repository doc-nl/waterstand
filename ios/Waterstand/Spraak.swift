// Alleen iOS: tests/test.sh compileren de bestanden zonder SwiftUI ook voor macOS.
#if os(iOS)
import AppIntents
import CoreLocation
import Foundation

// Vragen aan Siri (en in de Opdrachten-app): "Wat is de waterstand", "Wanneer is het hoogwater",
// "Wanneer is het laagwater". Het antwoord komt van het meetpunt het dichtst bij de huidige locatie;
// zonder locatie van het meetpunt dat de app laatst koos. De app gaat er niet voor open.
//
// Alleen in de app, niet in de widget (staat in membershipExceptions van het widget-target).
// De zinnen staan in het Nederlands in `WaterstandShortcuts`; de Engelse staan in AppShortcuts.xcstrings.

/// Wat er gevraagd wordt.
enum SpraakVraag {
    case waterstand, hoogwater, laagwater
}

struct WaterstandIntent: AppIntent {
    static var title: LocalizedStringResource = "Waterstand"
    static var description = IntentDescription("Zegt de huidige waterstand bij het dichtstbijzijnde meetpunt.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let tekst = await Spraak.antwoord(.waterstand)
        return .result(value: tekst, dialog: IntentDialog("\(tekst)"))
    }
}

struct HoogwaterIntent: AppIntent {
    static var title: LocalizedStringResource = "Hoogwater"
    static var description = IntentDescription("Zegt wanneer het volgende hoogwater is bij het dichtstbijzijnde meetpunt.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let tekst = await Spraak.antwoord(.hoogwater)
        return .result(value: tekst, dialog: IntentDialog("\(tekst)"))
    }
}

struct LaagwaterIntent: AppIntent {
    static var title: LocalizedStringResource = "Laagwater"
    static var description = IntentDescription("Zegt wanneer het volgende laagwater is bij het dichtstbijzijnde meetpunt.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let tekst = await Spraak.antwoord(.laagwater)
        return .result(value: tekst, dialog: IntentDialog("\(tekst)"))
    }
}

/// Zinnen voor Siri. Elke zin moet de naam van de app bevatten; omdat die "Waterstand" heet, is
/// "Wat is de waterstand" precies de vraag zelf.
struct WaterstandShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: WaterstandIntent(), phrases: [
            "Wat is de \(.applicationName)",
            "Hoe hoog is de \(.applicationName)",
            "Geef de \(.applicationName)",
            "\(.applicationName) nu",
        ], shortTitle: "Waterstand", systemImageName: "water.waves")
        AppShortcut(intent: HoogwaterIntent(), phrases: [
            "Wanneer is het hoogwater volgens \(.applicationName)",
            "Hoogwater in \(.applicationName)",
            "\(.applicationName) hoogwater",
        ], shortTitle: "Hoogwater", systemImageName: "arrow.up.to.line")
        AppShortcut(intent: LaagwaterIntent(), phrases: [
            "Wanneer is het laagwater volgens \(.applicationName)",
            "Laagwater in \(.applicationName)",
            "\(.applicationName) laagwater",
        ], shortTitle: "Laagwater", systemImageName: "arrow.down.to.line")
    }
}

enum Spraak {
    /// Het gesproken antwoord op een vraag, in de taal van de app.
    static func antwoord(_ vraag: SpraakVraag) async -> String {
        let defaults = UserDefaults.standard
        Taal.pasToe(defaults)
        Stations.refreshActive(defaults)

        var lat = Double.nan, lon = Double.nan
        if let loc = await huidigeLocatie() {
            lat = loc.coordinate.latitude
            lon = loc.coordinate.longitude
        } else if let plek = Plek.laad(defaults) {
            // Laatst bekende plek van de app
            lat = plek.lat
            lon = plek.lon
        }
        let auto = !lat.isNaN
        var station: Stations.Station?
        if auto {
            station = Stations.nearest(lat, lon, includeBare: defaults.bool(forKey: "bare"))
        } else {
            station = Stations.find(defaults.string(forKey: "station"))
        }
        guard let st = station else {
            return L("Ik weet niet waar je bent. Open de app Waterstand één keer en sta locatie toe, of kies daar een meetpunt.")
        }

        let now = Int(Date().timeIntervalSince1970)
        var station2 = st
        var data: WaterData?
        do {
            let bekend = Cache.load(st.code, now: now)
            if let prev = bekend, Rws.canUpdate(prev, now: now) {
                data = try await Rws.update(st.code, prev: prev, now: now)
            } else {
                let r = try await Rws.fetchWithFallback(st, auto: auto, lat: lat, lon: lon, now: now, bekend: bekend)
                station2 = r.station
                data = r.data
            }
            if let d = data { Cache.save(Cache.snapshot(d, code: station2.code)) }
        } catch {
            data = Cache.load(st.code, now: now)
        }
        guard let d = data, d.valid else {
            return L("Ik kan de gegevens van {0} nu niet ophalen. Probeer het straks nog eens.", st.naam)
        }

        switch vraag {
        case .waterstand: return waterstand(d, station2, now: now)
        case .hoogwater: return getij(d, station2, now: now, hoog: true)
        case .laagwater: return getij(d, station2, now: now, hoog: false)
        }
    }

    // MARK: - Zinnen

    static func waterstand(_ d: WaterData, _ st: Stations.Station, now: Int) -> String {
        var cm = d.lastMeasurement
        var t = d.lastMeasurementTime
        var verwacht = false
        if cm == WaterData.noValue {
            // Geen meting: dan de verwachting van nu (of het astronomisch getij)
            let slot = (now - d.gridStart) / WaterData.slotSeconds
            for s in [WaterData.verwachting, WaterData.astronomisch] {
                let v = d.valueAt(s, slot)
                if v != WaterData.noValue { cm = v; t = now; verwacht = true; break }
            }
        }
        if cm == WaterData.noValue { return L("Er is nu geen waterstand van {0}.", st.naam) }

        var zin = verwacht
            ? L("Bij {0} is de verwachte waterstand {1}.", st.naam, hoogte(cm, st))
            : L("De waterstand bij {0} is {1}.", st.naam, hoogte(cm, st))
        if !verwacht {
            let r = d.ratePerHour()
            if r != WaterData.noValue && abs(r) >= 2 {
                zin += " " + (r > 0 ? L("Het water stijgt {0} centimeter per uur.", r)
                                    : L("Het water daalt {0} centimeter per uur.", -r))
            } else if r != WaterData.noValue {
                zin += " " + L("De waterstand blijft vrijwel gelijk.")
            }
            if now - t > 30 * 60 { zin += " " + L("Gemeten om {0}.", Format.clock(t)) }
        }
        return zin
    }

    static func getij(_ d: WaterData, _ st: Stations.Station, now: Int, hoog: Bool) -> String {
        let info = d.shownTides(now)
        if hoog {
            guard info.hw.valid else { return L("Bij {0} kan ik geen volgend hoogwater vinden.", st.naam) }
            return L("Het volgende hoogwater bij {0} is {1}, {2}.", st.naam, moment(info.hw.time, now: now),
                     hoogte(info.hw.value, st))
        }
        guard info.lw.valid else { return L("Bij {0} kan ik geen volgend laagwater vinden.", st.naam) }
        if info.agger && info.lw2.valid {
            let a = min(info.lw.time, info.lw2.time) == info.lw.time ? info.lw : info.lw2
            let b = a.time == info.lw.time ? info.lw2 : info.lw
            return L("Het volgende laagwater bij {0} is een dubbel laagwater: {1}, {2}, en {3}, {4}.", st.naam,
                     moment(a.time, now: now), hoogte(a.value, st), moment(b.time, now: now), hoogte(b.value, st))
        }
        return L("Het volgende laagwater bij {0} is {1}, {2}.", st.naam, moment(info.lw.time, now: now),
                 hoogte(info.lw.value, st))
    }

    /// "om 14:20", "morgen om 03:10" of "zaterdag om 09:00".
    static func moment(_ t: Int, now: Int) -> String {
        let cal = Calendar.current
        let dt = Date(timeIntervalSince1970: TimeInterval(t)), nu = Date(timeIntervalSince1970: TimeInterval(now))
        let dagen = cal.dateComponents([.day], from: cal.startOfDay(for: nu), to: cal.startOfDay(for: dt)).day ?? 0
        let klok = Format.clock(t)
        switch dagen {
        case 0: return L("om {0}", klok)
        case 1: return L("morgen om {0}", klok)
        default:
            let f = DateFormatter()
            f.locale = Taal.huidig.locale
            f.dateFormat = "EEEE"
            return L("{0} om {1}", f.string(from: dt), klok)
        }
    }

    /// Hoogte om uit te spreken: "85 centimeter boven NAP", "12 centimeter onder NAP".
    static func hoogte(_ cm: Int, _ st: Stations.Station) -> String {
        let n = abs(cm)
        switch st.land {
        case .de:
            return L("{0} centimeter op de peilschaal", cm)
        case .be:
            return cm < 0 ? L("{0} centimeter onder TAW", n) : L("{0} centimeter boven TAW", n)
        case .nl:
            if st.has(Stations.M) {
                return cm < 0 ? L("{0} centimeter onder gemiddeld zeeniveau", n) : L("{0} centimeter boven gemiddeld zeeniveau", n)
            }
            return cm < 0 ? L("{0} centimeter onder NAP", n) : L("{0} centimeter boven NAP", n)
        }
    }

    // MARK: - Locatie

    /// Huidige locatie als de app toestemming heeft; hooguit 6 seconden wachten op een verse.
    static func huidigeLocatie() async -> CLLocation? {
        let m = CLLocationManager()
        let status = m.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return nil }
        if let l = m.location, -l.timestamp.timeIntervalSinceNow < 15 * 60 { return l }
        var sessie: AnyObject?
        if #available(iOS 18.0, *) { sessie = CLServiceSession(authorization: .whenInUse) }
        defer { _ = sessie }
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
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? m.location
        }
    }
}
#endif
