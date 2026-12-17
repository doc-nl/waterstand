import Foundation

/// Logica achter de meldingen bij een grens (zie Meldingen.swift voor het inplannen op de telefoon):
/// welke grenzen er gelden, wanneer de meting of de verwachting erover gaat, of een overschrijding al
/// gemeld is, en de tekst. Geen UIKit of UserNotifications, zodat het ook op de pc compileert.
enum Melding {
    /// Een grens waarbij een melding komt. `cls` = klasse van Rijkswaterstaat (0..3), of -1 voor een
    /// eigen grens of de ondergrens.
    struct Grens: Equatable {
        let level: Int
        let low: Bool
        let cls: Int

        func voorbij(_ v: Int) -> Bool { low ? v <= level : v >= level }

        /// Sleutel om bij te houden wat al gemeld is.
        func sleutel(_ code: String) -> String { "\(code)|\(low ? "o" : "b")|\(level)" }
    }

    /// Een periode waarin de waterstand voorbij een grens is (of verwacht wordt).
    struct Gebeurtenis {
        let grens: Grens
        /// Begin: eerste verwachte slot voorbij de grens, of de laatste meting als die er al voorbij is.
        let start: Int
        /// Laatste bekende moment voorbij de grens (einde van de verwachting als hij doorloopt).
        let eind: Int
        /// Hoogste (bij een ondergrens: laagste) waarde en wanneer.
        let piek: Int
        let piekTijd: Int
        /// Al gemeten voorbij de grens (niet alleen verwacht).
        let gemeten: Bool
        /// Laatste meting en wanneer, als `gemeten`.
        let meting: Int
        let metingTijd: Int
    }

    /// Grenzen bij een alarmstand (AppModel.warnMode: 0 = uit, -1 = Rijkswaterstaat, anders eigen niveau).
    static func grenzen(warnMode: Int, code: String?) -> [Grens] {
        if warnMode == 0 { return [] }
        if warnMode != -1 { return [Grens(level: warnMode, low: false, cls: -1)] }
        guard let g = Grenzen.levels(code) else { return [] }
        var out: [Grens] = []
        for k in 0..<4 { if let lv = g.upper[k] { out.append(Grens(level: lv, low: false, cls: k)) } }
        if let lv = g.low { out.append(Grens(level: lv, low: true, cls: -1)) }
        return out
    }

    /// Alle perioden voorbij een grens, vanaf de laatste meting tot het einde van de verwachting.
    static func gebeurtenissen(_ d: WaterData, _ grenzen: [Grens]) -> [Gebeurtenis] {
        guard d.valid else { return [] }
        var out: [Gebeurtenis] = []
        let heeftMeting = d.lastMeasurement != WaterData.noValue
        var start = heeftMeting
            ? (d.lastMeasurementTime - d.gridStart + WaterData.slotSeconds / 2) / WaterData.slotSeconds : WaterData.nowSlot
        start = max(0, start)
        for g in grenzen {
            var bezig = false, gemeten = false
            var begin = 0, eind = 0, piek = 0, piekTijd = 0
            func sluit() {
                out.append(Gebeurtenis(grens: g, start: begin, eind: eind, piek: piek, piekTijd: piekTijd,
                                       gemeten: gemeten, meting: gemeten ? d.lastMeasurement : WaterData.noValue,
                                       metingTijd: gemeten ? d.lastMeasurementTime : 0))
                bezig = false
                gemeten = false
            }
            if heeftMeting && g.voorbij(d.lastMeasurement) {
                bezig = true
                gemeten = true
                begin = d.lastMeasurementTime
                eind = begin
                piek = d.lastMeasurement
                piekTijd = begin
                // Terug in de metingen naar het begin van deze periode (gaten overslaan)
                var i = min(start, WaterData.gridSlots - 1)
                while i >= 0 {
                    let v = d.values[WaterData.meting][i]
                    if v != WaterData.noValue {
                        if !g.voorbij(v) { break }
                        begin = min(begin, d.timeOf(i))
                    }
                    i -= 1
                }
            }
            // De verwachting pas na de laatste meting: daarvoor weten we wat er echt gemeten is
            let eerste = heeftMeting ? start + 1 : start
            if eerste < WaterData.gridSlots {
                for i in eerste..<WaterData.gridSlots {
                    let v = d.values[WaterData.verwachting][i]
                    if v == WaterData.noValue { continue }
                    let t = d.timeOf(i)
                    if g.voorbij(v) {
                        if !bezig {
                            bezig = true
                            begin = t
                            piek = v
                            piekTijd = t
                        }
                        eind = t
                        if g.low ? v < piek : v > piek {
                            piek = v
                            piekTijd = t
                        }
                    } else if bezig && t > begin {
                        sluit()
                    }
                }
            }
            if bezig { sluit() }
        }
        return out.sorted { $0.start < $1.start }
    }

    /// Hoe ver een gemelde periode mag verschuiven (de verwachting verandert) en toch dezelfde blijft.
    static let marge = 3600

    /// Is deze periode al gemeld? `gedaan` = laatst bekende moment van de gemelde periode bij die grens.
    static func alGemeld(_ e: Gebeurtenis, gedaan: Int?) -> Bool {
        guard let g = gedaan else { return false }
        return g >= e.start - marge && g <= e.eind + marge
    }

    // MARK: - Tekst

    static func naam(_ g: Grens) -> String {
        if g.low { return L("Verlaagde waterstand") }
        switch g.cls {
        case 0: return L("Licht verhoogd")
        case 1: return L("Verhoogde waterstand")
        case 2: return L("Hoogwater")
        case 3: return L("Extreem hoogwater")
        default: return L("Eigen grens")
        }
    }

    /// Tijd, met dag als het niet vandaag is ("za 14:20").
    static func dagKlok(_ t: Int, nu: Int) -> String {
        let cal = Calendar.current
        let a = Date(timeIntervalSince1970: TimeInterval(t)), b = Date(timeIntervalSince1970: TimeInterval(nu))
        return cal.isDate(a, inSameDayAs: b) ? Format.clock(t) : Format.weekday(t) + " " + Format.clock(t)
    }

    /// Titel en tekst van de melding. `verschuif` telt op bij getoonde waarden (ALAT), `eenheid` = "cm NAP".
    /// `nu` = moment waarop de melding verschijnt.
    static func tekst(_ e: Gebeurtenis, meetpunt: String, eenheid: String, verschuif: Int, nu: Int) -> (String, String) {
        func w(_ v: Int) -> String { Format.signed(v + verschuif) + " " + eenheid }
        let wat = naam(e.grens)
        let grens = e.grens.low ? L("onder {0}", w(e.grens.level)) : L("boven {0}", w(e.grens.level))
        let titel = "\(meetpunt): \(wat)"
        var regels: [String] = []
        if e.gemeten {
            regels.append(L("Gemeten {0} om {1}, {2}.", w(e.meting), Format.clock(e.metingTijd), grens))
        } else if e.start <= nu + 300 {
            regels.append(L("Verwachting: nu {0}.", grens))
        } else {
            regels.append(L("Verwacht om {0}: {1}.", dagKlok(e.start, nu: nu), grens))
        }
        // Hoogste/laagste alleen als dat nog komt
        if e.piekTijd > max(nu, e.metingTijd) {
            regels.append(e.grens.low ? L("Laagste {0} om {1}.", w(e.piek), dagKlok(e.piekTijd, nu: nu))
                                      : L("Hoogste {0} om {1}.", w(e.piek), dagKlok(e.piekTijd, nu: nu)))
        }
        return (titel, regels.joined(separator: " "))
    }
}
