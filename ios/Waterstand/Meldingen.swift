import BackgroundTasks
import UIKit
import UserNotifications

/// Pushmelding (lokaal, zonder server) zodra de waterstand een alarmgrens passeert.
///
/// Werkwijze: na elk ophalen (in de app, of op de achtergrond via iOS "Ververs op achtergrond")
/// worden de overschrijdingen uit de verwachting van Rijkswaterstaat als lokale meldingen op het
/// juiste tijdstip ingepland. Is de grens al gemeten of is het moment al voorbij, dan komt de melding
/// meteen. Elke periode voorbij een grens wordt één keer gemeld. Alleen het meetpunt dat de app het
/// laatst toonde wordt gevolgd. iOS bepaalt zelf hoe vaak de achtergrondtaak draait; de
/// ingeplande meldingen komen ook zonder die taak, maar dan op basis van de laatst opgehaalde verwachting.
@MainActor
enum Meldingen {
    static let taakID = "io.github.docnl.waterstand.melding"
    private static let prefix = "grens-"
    static let prefAan = "melding", prefVooraf = "meldingVooraf"
    private static let prefCode = "meldingCode", prefGedaan = "meldingGedaan", prefGepland = "meldingGepland"
    /// Hoeveel minuten van tevoren (0 = op het moment van overschrijden).
    static let voorafStanden = [0, 30, 60, 120, 180]
    /// Hoe ver vooruit meldingen worden ingepland en hoeveel er maximaal klaarstaan.
    private static let maxGepland = 20

    private static var defaults: UserDefaults { .standard }

    static var aan: Bool { defaults.bool(forKey: prefAan) }
    static var vooraf: Int {
        let v = defaults.integer(forKey: prefVooraf)
        return voorafStanden.contains(v) ? v : 0
    }

    // MARK: - Aan/uit

    /// Zet de meldingen aan (vraagt toestemming) of uit. Geeft terug of ze nu aan staan.
    static func zet(_ aan: Bool) async -> Bool {
        let center = UNUserNotificationCenter.current()
        if !aan {
            defaults.set(false, forKey: prefAan)
            await keten?.value
            await wisGepland()
            return false
        }
        let ok = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        defaults.set(ok, forKey: prefAan)
        if ok { planAchtergrond() }
        return ok
    }

    /// Mag de app meldingen tonen (instelling van iOS)?
    static func toegestaan() async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        return s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
            || s.authorizationStatus == .ephemeral
    }

    // MARK: - Plannen

    /// Uitgestelde planronde vanuit de app (zie AppModel.herplanMeldingen).
    static var wacht: Task<Void, Never>?

    /// Planrondes na elkaar, nooit door elkaar heen.
    private static var keten: Task<Void, Never>?

    /// Na nieuwe gegevens: meldingen voor dit meetpunt opnieuw inplannen (achter een lopende ronde aan).
    static func herplan(_ d: WaterData, station st: Stations.Station) async {
        let vorige = keten
        let t = Task { @MainActor in
            await vorige?.value
            await plan(d, station: st)
        }
        keten = t
        await t.value
    }

    private static func plan(_ d: WaterData, station st: Stations.Station) async {
        defaults.set(st.code, forKey: prefCode)
        let warn = defaults.object(forKey: "warn") as? Int ?? -1
        let grenzen = aan ? Melding.grenzen(warnMode: warn, code: st.code) : []
        await wisGepland()
        guard !grenzen.isEmpty, await toegestaan() else { return }

        let nu = Int(Date().timeIntervalSince1970)
        var gedaan = defaults.dictionary(forKey: prefGedaan) as? [String: Int] ?? [:]
        // Wat vorige keer was ingepland en intussen is verschenen, telt als gemeld (per grens paren begin, moment)
        let gepland = defaults.dictionary(forKey: prefGepland) as? [String: [Int]] ?? [:]
        for (k, v) in gepland {
            for j in stride(from: 0, to: v.count - 1, by: 2) where v[j + 1] <= nu {
                gedaan[k] = max(gedaan[k] ?? .min, v[j])
            }
        }
        var nieuwGepland: [String: [Int]] = [:]

        let alat = defaults.bool(forKey: "alat") ? Alat.offset(st) : nil
        let eenheid = alat != nil ? "cm ALAT" : st.eenheid
        let verschuif = alat ?? 0
        let lead = vooraf * 60
        let center = UNUserNotificationCenter.current()
        var aantal = 0

        for e in Melding.gebeurtenissen(d, grenzen) {
            let k = e.grens.sleutel(st.code)
            if Melding.alGemeld(e, gedaan: gedaan[k]) {
                // Lopende periode: bijhouden tot waar hij al gemeld is
                if e.start <= nu, let g = gedaan[k] { gedaan[k] = max(g, min(e.eind, nu)) }
                continue
            }
            let moment = e.gemeten ? nu : e.start - lead
            let inhoud = UNMutableNotificationContent()
            let (titel, tekst) = Melding.tekst(e, meetpunt: st.naam, eenheid: eenheid, verschuif: verschuif,
                                               nu: max(nu, moment))
            inhoud.title = titel
            inhoud.body = tekst
            inhoud.sound = .default
            inhoud.threadIdentifier = st.code
            inhoud.userInfo = ["code": st.code]
            let trigger: UNNotificationTrigger?
            if moment <= nu + 5 {
                trigger = nil  // meteen
                gedaan[k] = max(e.start, min(e.eind, nu))
            } else {
                guard aantal < maxGepland else { continue }
                trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(moment - nu), repeats: false)
                nieuwGepland[k, default: []] += [e.start, moment]
                aantal += 1
            }
            let id = prefix + k + "|" + String(e.start)
            try? await center.add(UNNotificationRequest(identifier: id, content: inhoud, trigger: trigger))
        }
        // Oude sleutels (langer dan twee dagen geleden) opruimen
        gedaan = gedaan.filter { $0.value > nu - 2 * 86400 }
        defaults.set(gedaan, forKey: prefGedaan)
        defaults.set(nieuwGepland, forKey: prefGepland)
    }

    /// Alle nog niet verschenen meldingen van de app weghalen.
    private static func wisGepland() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    // MARK: - Achtergrond

    /// Vraag iOS om over ongeveer een half uur weer op de achtergrond te verversen.
    static func planAchtergrond() {
        guard aan else { return }
        let r = BGAppRefreshTaskRequest(identifier: taakID)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }

    /// De achtergrondtaak: gegevens van het gevolgde meetpunt verversen en opnieuw plannen.
    static func achtergrond() async {
        guard aan else { return }
        Taal.pasToe()  // de app kan op de achtergrond starten zonder scherm
        planAchtergrond()
        guard let code = defaults.string(forKey: prefCode) else { return }
        let nu = Int(Date().timeIntervalSince1970)
        let vorige = Cache.load(code, now: nu)
        guard let st = Stations.find(code) else {
            // Duits meetpunt waarvan de lijst nog niet geladen is: dan met wat er is
            return
        }
        do {
            let d: WaterData
            if let vorige, Rws.canUpdate(vorige, now: nu) {
                d = try await Rws.update(code, prev: vorige, now: nu)
            } else {
                d = try await Rws.fetchWithFallback(st, auto: false, lat: .nan, lon: .nan, now: nu,
                                                    bekend: vorige).data
            }
            Cache.saveNow(Cache.snapshot(d, code: code))
            await herplan(d, station: st)
        } catch {
            if let vorige { await herplan(vorige, station: st) }
        }
    }
}

/// Meldingen ook tonen als de app open is.
final class MeldingDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = MeldingDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
