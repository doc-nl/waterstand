import SwiftUI  // niet in de logica-tests (test.sh): AppModel hoort bij de app

/// Instellingen voor de pushmelding bij een grens (zie Meldingen.swift).
extension AppModel {
    /// Melding aan? (Alleen echt aan als iOS het ook toestaat.)
    var meldingOn: Bool { Meldingen.aan }

    func setMelding(_ aan: Bool) {
        objectWillChange.send()
        Task {
            let ok = await Meldingen.zet(aan)
            objectWillChange.send()
            if aan && !ok {
                showToast(L("Meldingen staan uit voor Waterstand in de instellingen van iOS"))
            }
            if ok { herplanMeldingen() }
        }
    }

    /// Minuten van tevoren (0 = bij overschrijding).
    var meldingVooraf: Int { Meldingen.vooraf }

    func stepMeldingVooraf(_ dir: Int) {
        let s = Meldingen.voorafStanden
        let i = s.firstIndex(of: Meldingen.vooraf) ?? 0
        let j = max(0, min(s.count - 1, i + dir))
        objectWillChange.send()
        UserDefaults.standard.set(s[j], forKey: Meldingen.prefVooraf)
        herplanMeldingen()
    }

    var meldingVoorafLabel: String {
        let m = Meldingen.vooraf
        if m == 0 { return L("bij grens") }
        if m < 60 { return L("{0} min", m) }
        return L("{0} uur", m / 60)
    }

    /// Meldingen opnieuw inplannen voor het getoonde meetpunt.
    func herplanMeldingen() {
        guard let st = station, shown.valid else { return }
        let d = shown
        Task { await Meldingen.herplan(d, station: st) }
    }
}
