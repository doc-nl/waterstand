import Accessibility
import SwiftUI
import UIKit

// Toegankelijkheid: VoiceOver (grafiek voorlezen, Audio Graphs, acties in plaats van gebaren)
// Tekstgrootte (Dynamic Type) voor de vaste lettergroottes van het ontwerp, namen voor
// Stembediening en onderstreepte links.

// MARK: - Tekstgrootte

/// Het ontwerp gebruikt vaste lettergroottes (zoals de schermen van de firmware). Die schalen hier
/// mee met de Tekstgrootte van de telefoon, met een bovengrens zodat de schermen blijven passen.
enum Schaal {
    /// Hoofdscherm, maanscherm en getijkalender: vaste opbouw, dus maar beperkt groter.
    static let hoofdMax: CGFloat = 1.25
    /// Lijsten en tekstschermen (instellingen, informatie): mogen verder groeien.
    static let overigMax: CGFloat = 1.6

    /// Lettergrootte `size` (ontworpen voor de standaard Tekstgrootte) geschaald volgens de
    /// instelling van de telefoon, hooguit `cap` keer zo groot.
    static func size(_ size: CGFloat, max cap: CGFloat) -> CGFloat {
        min(UIFontMetrics(forTextStyle: .body).scaledValue(for: size), size * cap)
    }
}

extension Font {
    /// Systeemletter die meeschaalt met Tekstgrootte (lijsten, uitleg, instellingen).
    static func app(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: Schaal.size(size, max: Schaal.overigMax), weight: weight)
    }

    /// Systeemletter die beperkt meeschaalt (hoofdscherm, maanscherm, getijkalender).
    static func hoofd(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: Schaal.size(size, max: Schaal.hoofdMax), weight: weight)
    }
}

/// Bouwt de inhoud opnieuw op als de Tekstgrootte verandert, zodat de vaste maten meegaan.
struct VolgTekstgrootte: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content.id(typeSize)
    }
}

extension View {
    func volgTekstgrootte() -> some View { modifier(VolgTekstgrootte()) }
}

// MARK: - Voorlezen

enum Voorlezen {
    /// De taal die in de app gekozen is, zodat VoiceOver Engelse teksten niet met een Nederlandse
    /// stem leest (of andersom) als de telefoon op een andere taal staat.
    @MainActor
    static func zetTaal() {
        UIApplication.shared.accessibilityLanguage = Taal.huidig.locale.identifier.replacingOccurrences(of: "_", with: "-")
    }

    /// Laat VoiceOver een korte melding uitspreken (na een actie zonder zichtbare focuswissel).
    static func meld(_ text: String) {
        guard UIAccessibility.isVoiceOverRunning, !text.isEmpty else { return }
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    /// "14:20" of "za 14:20" voor een tijdstip (in seconden), zonder AppModel.
    static func dagTijd(_ t: Int) -> String {
        let clock = Format.clock(t)
        if Calendar.current.isDate(Date(timeIntervalSince1970: TimeInterval(t)), inSameDayAs: Date()) { return clock }
        return Format.weekday(t) + " " + clock
    }
}

extension AppModel {
    /// "stijgt 6 cm per uur", "daalt 4 cm per uur", "gelijk", of nil zonder trend.
    var trendZin: String? {
        guard shown.valid, shown.lastSlot >= 0 else { return nil }
        let rate = shown.ratePerHour()
        if rate == WaterData.noValue { return nil }
        if rate > 0 { return L("stijgt {0} cm per uur", rate) }
        if rate < 0 { return L("daalt {0} cm per uur", -rate) }
        return L("gelijk")
    }

    /// Het grote getal als één zin: "Waterstand +85 cm NAP, stijgt 6 cm per uur".
    var hoofdZin: String {
        guard shown.valid, shown.lastSlot >= 0, shown.lastMeasurement != WaterData.noValue else {
            return L("Geen actuele meting")
        }
        var s = L("Waterstand {0} {1}", Format.signed(display(shown.lastMeasurement)), unitShown)
        if let t = trendZin { s += ", " + t }
        return s
    }

    /// Volgend hoog- en laagwater als zinnen, voor VoiceOver.
    var getijZin: String {
        guard shown.valid else { return "" }
        let ti = shown.shownTides(max(shown.fetchedAt, now))
        var parts: [String] = []
        if ti.hw.valid {
            parts.append(L("Hoogwater om {0}, {1} cm", dayClock(ti.hw.time), Format.signed(display(ti.hw.value))))
        }
        if ti.lw.valid {
            parts.append(L("Laagwater om {0}, {1} cm", dayClock(ti.lw.time), Format.signed(display(ti.lw.value))))
        }
        if !parts.isEmpty {
            parts.append(ti.verwacht ? L("Volgens de verwachting") : L("Volgens het astronomisch getij"))
        }
        return parts.joined(separator: ". ")
    }

    /// Uren t.o.v. nu waar de cursorlijn staat (of nu, als er geen cursor is).
    private var cursorUur: Double {
        let s = cursorLineSlot
        guard s >= 0 else { return max(viewFrom, min(viewTo, 0)) }
        return Double(s - WaterData.nowSlot) / Double(WaterData.slotsPerHour)
    }

    /// Wat de grafiek laat zien, voorgelezen als waarde van de grafiek.
    var grafiekSamenvatting: String {
        guard shown.valid else { return L("Geen gegevens") }
        var zinnen: [String] = []
        let c = cursorLineSlot
        if c >= 0 {
            // Cursor geplaatst: alle lijnen op dat tijdstip
            var parts: [String] = []
            let m = shown.measuredAt(c)
            if m != WaterData.noValue { parts.append(L("gemeten {0}", Format.signed(display(m)))) }
            let f = shown.valueAt(WaterData.verwachting, c)
            if f != WaterData.noValue && m == WaterData.noValue {
                parts.append(L("verwacht {0}", Format.signed(display(f))))
            }
            let a = shown.valueAt(WaterData.astronomisch, c)
            if a != WaterData.noValue { parts.append(L("astronomisch {0}", Format.signed(display(a)))) }
            let what = parts.isEmpty ? L("geen data") : parts.joined(separator: ", ") + " " + unitShown
            zinnen.append(cursorLabel(c) + ": " + what)
        } else {
            zinnen.append(hoofdZin)
        }
        let g = getijZin
        if !g.isEmpty { zinnen.append(g) }
        let w = warning
        if w.active {
            let what = w.low ? L("Verlaagde waterstand")
                : w.cls >= 0 ? Theme.classNames[w.cls] : L("Boven {0}", Format.signed(display(w.level)))
            zinnen.append(w.exceedance.active ? what : L("{0} om {1}", what, dayClock(w.exceedance.time)))
        }
        zinnen.append(vensterZin)
        return zinnen.joined(separator: ". ")
    }

    /// "Van 12 uur terug tot 12 uur vooruit".
    var vensterZin: String {
        func deel(_ h: Double) -> String {
            let r = Format.reach(abs(h)).replacingOccurrences(of: "+", with: "")
            if abs(h) < 0.5 { return L("nu") }
            return h < 0 ? L("{0} terug", r) : L("{0} vooruit", r)
        }
        return L("Van {0} tot {1}", deel(viewFrom), deel(viewTo))
    }

    /// Cursor één stap verder of terug (VoiceOver: veeg omhoog of omlaag). Een stap is ongeveer
    /// 1/24 van het venster, op hele 10 minuten; voorbij de rand schuift het venster mee.
    func stapCursor(_ dir: Int) {
        let sph = Double(WaterData.slotsPerHour)
        let step = max(1 / sph, ((viewTo - viewFrom) / 24 * sph).rounded() / sph)
        let t = cursorUur + Double(dir) * step
        if t > viewTo { panBy(t - viewTo) } else if t < viewFrom { panBy(t - viewFrom) }
        setCursor(t)
    }

    /// In- of uitzoomen rond de cursor (of nu), met melding van het nieuwe venster.
    func zoomVoorlezen(_ scale: Double) {
        zoomBy(scale, focus: cursorUur)
        Voorlezen.meld(vensterZin)
    }

    /// Het venster een half venster eerder of later, met melding.
    func schuifVoorlezen(_ dir: Int) {
        panBy(Double(dir) * (viewTo - viewFrom) / 2)
        Voorlezen.meld(vensterZin)
    }

    /// Volgend of vorig meetpunt (zoals vegen over de naam), met melding van het nieuwe meetpunt.
    func meetpuntVoorlezen(_ dir: Int) {
        let voor = station
        stationStep(dir)
        if station !== voor, let naam = station?.naam {
            Voorlezen.meld(naam)
        } else if let toast {
            Voorlezen.meld(toast)
        }
    }

    /// Gegevens voor Audio Graphs: de zichtbare lijnen, hooguit ~200 punten per lijn.
    var grafiekGegevens: GrafiekGegevens {
        let d = shown
        let sph = Double(WaterData.slotsPerHour)
        let a = max(0, Int((Double(WaterData.nowSlot) + viewFrom * sph).rounded(.down)))
        let b = min(WaterData.gridSlots - 1, Int((Double(WaterData.nowSlot) + viewTo * sph).rounded(.up)))
        let stride = max(1, (b - a) / 200)
        var reeksen: [GrafiekGegevens.Reeks] = []
        var lo = Double.greatestFiniteMagnitude, hi = -Double.greatestFiniteMagnitude
        let namen = [(WaterData.meting, L("Gemeten")), (WaterData.verwachting, L("Verwacht")),
                     (WaterData.astronomisch, L("Astronomisch"))]
        if d.valid && a <= b {
            for (s, naam) in namen where d.hasSeries(s) {
                var punten: [(Double, Double)] = []
                var i = a
                while i <= b {
                    let v = s == WaterData.meting ? d.measuredAt(i) : d.valueAt(s, i)
                    if v != WaterData.noValue {
                        let y = Double(display(v))
                        punten.append((Double(i - WaterData.nowSlot) / sph, y))
                        lo = min(lo, y)
                        hi = max(hi, y)
                    }
                    i += stride
                }
                if !punten.isEmpty { reeksen.append(GrafiekGegevens.Reeks(naam: naam, punten: punten)) }
            }
        }
        if lo > hi { lo = -100; hi = 100 }
        return GrafiekGegevens(titel: L("Waterstand {0}", station?.naam ?? ""), samenvatting: getijZin,
                               eenheid: unitShown, van: viewFrom, tot: viewTo, nu: AppModel.nowS(),
                               lo: lo, hi: hi, reeksen: reeksen)
    }
}

// MARK: - Audio Graphs

/// Momentopname van de grafiek, los van het model (Audio Graphs vraagt hem op wanneer het wil).
struct GrafiekGegevens {
    struct Reeks {
        let naam: String
        let punten: [(Double, Double)]  // uren t.o.v. nu, waarde in de getoonde eenheid
    }

    let titel: String
    let samenvatting: String
    let eenheid: String
    let van: Double
    let tot: Double
    let nu: Int
    let lo: Double
    let hi: Double
    let reeksen: [Reeks]
}

struct WaterstandAudioGrafiek: AXChartDescriptorRepresentable {
    let g: GrafiekGegevens

    func makeChartDescriptor() -> AXChartDescriptor {
        let nu = g.nu
        let eenheid = g.eenheid
        let xAs = AXNumericDataAxisDescriptor(
            title: L("Tijd"),
            range: g.van...max(g.van + 0.1, g.tot),
            gridlinePositions: [0]
        ) { h in Voorlezen.dagTijd(nu + Int((h * 3600).rounded())) }
        let yAs = AXNumericDataAxisDescriptor(
            title: eenheid,
            range: g.lo...max(g.lo + 1, g.hi),
            gridlinePositions: []
        ) { v in "\(Format.signed(Int(v.rounded()))) \(eenheid)" }
        let reeksen = g.reeksen.map { r in
            AXDataSeriesDescriptor(name: r.naam, isContinuous: true,
                                   dataPoints: r.punten.map { AXDataPoint(x: $0.0, y: $0.1) })
        }
        return AXChartDescriptor(title: g.titel, summary: g.samenvatting, xAxis: xAs, yAxis: yAs,
                                 additionalAxes: [], series: reeksen)
    }
}

// MARK: - Grafiek voor VoiceOver

/// De grafiek als één VoiceOver-element: label, samenvatting als waarde, veeg omhoog/omlaag
/// verschuift de cursor, acties voor zoomen en schuiven, en Audio Graphs.
struct GrafiekToegankelijk: ViewModifier {
    @ObservedObject var model: AppModel

    func body(content: Content) -> some View {
        content
            .accessibilityElement()
            .accessibilityLabel(L("Grafiek van de waterstand"))
            .accessibilityValue(model.grafiekSamenvatting)
            .accessibilityHint(L("Veeg omhoog of omlaag om door de tijd te gaan."))
            .accessibilityInputLabels([L("Grafiek"), L("Grafiek van de waterstand")])
            .accessibilityAdjustableAction { dir in
                switch dir {
                case .increment: model.stapCursor(1)
                case .decrement: model.stapCursor(-1)
                @unknown default: break
                }
            }
            .accessibilityAction(named: L("Inzoomen")) { model.zoomVoorlezen(2) }
            .accessibilityAction(named: L("Uitzoomen")) { model.zoomVoorlezen(0.5) }
            .accessibilityAction(named: L("Eerder")) { model.schuifVoorlezen(-1) }
            .accessibilityAction(named: L("Later")) { model.schuifVoorlezen(1) }
            .accessibilityAction(named: L("Terug naar nu")) {
                model.resetView()
                Voorlezen.meld(model.hoofdZin)
            }
            .accessibilityChartDescriptor(WaterstandAudioGrafiek(g: model.grafiekGegevens))
    }
}

extension View {
    func grafiekToegankelijk(_ model: AppModel) -> some View { modifier(GrafiekToegankelijk(model: model)) }
}

// MARK: - Links in lopende tekst

extension Text {
    /// Tekst met Markdown-links, onderstreept: alleen een andere kleur valt niet genoeg op.
    init(metLinks markdown: String) {
        var a = (try? AttributedString(markdown: markdown)) ?? AttributedString(markdown)
        let links = a.runs.filter { $0.link != nil }.map(\.range)
        for r in links {
            a[r].underlineStyle = Text.LineStyle.single
            a[r].foregroundColor = Theme.meas
        }
        self.init(a)
    }
}
