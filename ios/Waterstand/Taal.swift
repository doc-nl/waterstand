import Foundation

/// Taal van de app. Alle teksten staan in de code in het Nederlands; `L("...")` zoekt de vertaling op
/// in de tabel van de gekozen taal (Taal+EN.swift). Ontbreekt een vertaling, dan blijft het Nederlands.
///
/// Een taal toevoegen (bijvoorbeeld Duits):
/// 1. een geval `de` in `Taal`, met `naam`, `locale` en `tabel`;
/// 2. een bestand Taal+DE.swift met `static let tabelDE: [String: String]`, een kopie van Taal+EN.swift
///    met Duitse waarden (de sleutels blijven Nederlands);
/// 3. `python3 tools/controleer_vertalingen.py` om te zien of er teksten ontbreken.
enum Taal: String, CaseIterable, Identifiable {
    case nl, en

    var id: String { rawValue }

    /// Instelling in UserDefaults: "auto" (volgt het toestel), of de code van een taal.
    static let prefKey = "taal"

    /// De taal die nu geldt. Standaard Nederlands (zo blijven de tests in het Nederlands);
    /// de app en de widgets zetten hem bij het starten met `pasToe`.
    static var huidig: Taal = .nl

    /// Naam van de taal in die taal zelf, voor de keuzelijst.
    var naam: String {
        switch self {
        case .nl: return "Nederlands"
        case .en: return "English"
        }
    }

    /// Voor datums, maand- en dagnamen.
    var locale: Locale {
        switch self {
        case .nl: return Locale(identifier: "nl_NL")
        case .en: return Locale(identifier: "en_GB")
        }
    }

    /// Decimaalteken: komma in het Nederlands (en Duits), punt in het Engels.
    var komma: String { self == .en ? "." : "," }

    fileprivate var tabel: [String: String]? {
        switch self {
        case .nl: return nil
        case .en: return Taal.tabelEN
        }
    }

    /// Taal bij een instelling: een vaste taal, of bij "auto" (of niets) de taal van het toestel.
    static func kies(_ pref: String?) -> Taal {
        if let p = pref, let t = Taal(rawValue: p) { return t }
        return toestel
    }

    /// De eerste taal in de voorkeuren van het toestel die de app kent; anders Engels.
    static var toestel: Taal {
        for id in Locale.preferredLanguages {
            if let t = Taal(rawValue: String(id.prefix(2)).lowercased()) { return t }
        }
        return .en
    }

    /// Zet de taal volgens de instelling in UserDefaults.
    static func pasToe(_ defaults: UserDefaults = .standard) {
        huidig = kies(defaults.string(forKey: prefKey))
    }

    /// Getal met één decimaal en het decimaalteken van de taal: "1,5" of "1.5".
    static func decimaal(_ v: Double, _ format: String = "%.1f") -> String {
        let s = String(format: format, v)
        return huidig.komma == "." ? s : s.replacingOccurrences(of: ".", with: huidig.komma)
    }
}

/// Vertaling van een Nederlandse tekst in de huidige taal. `{0}`, `{1}` … worden vervangen door
/// de argumenten: `L("Data van {0}", tijd)`.
func L(_ nl: String, _ args: Any...) -> String {
    var s = Taal.huidig.tabel?[nl] ?? nl
    for (i, a) in args.enumerated() {
        s = s.replacingOccurrences(of: "{\(i)}", with: "\(a)")
    }
    return s
}
