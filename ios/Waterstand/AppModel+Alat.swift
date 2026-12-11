import SwiftUI  // niet in de logica-tests (test.sh): AppModel hoort bij de app

/// Hoogte t.o.v. ALAT in plaats van NAP (instelling), en de kaartdiepte voor de echte waterdiepte.
/// De gegevens blijven intern in cm NAP; alleen wat op het scherm staat schuift op.
extension AppModel {
    static let chartDepthMin = -500, chartDepthMax = 3000

    /// Instelling "Hoogte t.o.v. ALAT". Geldt alleen bij meetpunten met een ALAT-waarde.
    var alatOn: Bool {
        get { UserDefaults.standard.bool(forKey: "alat") }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue, forKey: "alat")
        }
    }

    /// Kaartdiepte in cm onder ALAT, zoals in de zeekaart (negatief = droogvallend); 0 = niet ingevuld.
    var chartDepth: Int {
        get { UserDefaults.standard.integer(forKey: "chartDepth") }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(max(AppModel.chartDepthMin, min(AppModel.chartDepthMax, newValue)),
                                      forKey: "chartDepth")
        }
    }

    func stepChartDepth(_ dir: Int) { chartDepth += dir * 10 }

    /// NAP boven ALAT bij het huidige meetpunt, of nil als ALAT daar niet zinvol is.
    var alatOffset: Int? { Alat.offset(station) }

    /// Staat het scherm nu in cm ALAT?
    var showsAlat: Bool { alatOn && alatOffset != nil }

    /// Een waarde in cm NAP zoals hij getoond wordt (in cm ALAT als dat aan staat).
    func display(_ nap: Int) -> Int {
        guard nap != WaterData.noValue, showsAlat, let o = alatOffset else { return nap }
        return nap + o
    }

    /// Wat er bij een getoonde waarde opgeteld is (0 bij NAP).
    var displayShift: Int { showsAlat ? alatOffset ?? 0 : 0 }

    /// Eenheid naast het grote getal.
    var unitShown: String { showsAlat ? "cm ALAT" : station?.eenheid ?? "cm NAP" }

    /// "diepte 3,4 m" (of "droog") bij een stand in cm NAP, als ALAT aan staat en er een
    /// kaartdiepte is ingevuld; anders nil.
    func depthText(_ nap: Int) -> String? {
        guard showsAlat, chartDepth != 0, nap != WaterData.noValue else { return nil }
        let d = Alat.depth(chartDepth: chartDepth, aboveAlat: display(nap))
        return d <= 0 ? "droog" : "diepte " + AppModel.meters(d)
    }

    /// 340 -> "3,4 m", -50 -> "−0,5 m".
    static func meters(_ cm: Int) -> String {
        let s = String(format: "%.1f", Double(cm) / 100).replacingOccurrences(of: ".", with: ",")
        return s.replacingOccurrences(of: "-", with: Format.minus) + " m"
    }
}
