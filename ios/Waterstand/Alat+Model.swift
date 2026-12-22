import Foundation

/// Waterstand t.o.v. ALAT (Approximate Lowest Astronomical Tide; tot 1-1-2026 LAT): het vlak
/// waarop de dieptes in de zeekaarten van kust, Waddenzee en Zeeuwse wateren staan. Waterstand
/// boven ALAT plus de kaartdiepte is de echte waterdiepte. Rijkswaterstaat levert alles t.o.v.
/// NAP; de vaste afstand NAP–ALAT per meetpunt staat in Alat.swift (gegenereerd).
enum Alat {
    static let bron = "Dienst der Hydrografie (NLLAT2018), publiek domein"
    static let infoURL = URL(string: "https://www.nsgi.nl/-/referentievlak-waterdiepte-lat-heet-nu-alat")!

    /// Hoeveel cm NAP boven ALAT ligt bij dit meetpunt, of nil als ALAT daar niet zinvol is
    /// (rivieren zonder ALAT, meren, achter een sluis, buitenland, platforms op zee die t.o.v. MSL meten).
    static func offset(_ st: Stations.Station?) -> Int? {
        guard let st, st.land == .nl, !st.has(Stations.M) else { return nil }
        return napBovenAlat[st.code]
    }

    /// Gedeeld met de widgets: die draaien los van de app en kunnen de gewone instellingen niet lezen.
    static let groep = "group.io.github.docnl.waterstand"

    /// Staat "Hoogte t.o.v. ALAT" aan? Voor de widgets; de app zelf gebruikt `AppModel.alatOn`.
    static var aanInWidgets: Bool {
        get { UserDefaults(suiteName: groep)?.bool(forKey: "alat") ?? false }
        set { UserDefaults(suiteName: groep)?.set(newValue, forKey: "alat") }
    }

    /// Echte waterdiepte in cm: kaartdiepte (cm onder ALAT) plus de stand boven ALAT.
    static func depth(chartDepth: Int, aboveAlat: Int) -> Int { chartDepth + aboveAlat }
}
