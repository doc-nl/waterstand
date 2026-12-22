import SwiftUI
import WidgetKit

/// Wat de widgets laten zien, afgeleid van de gegevens op het moment van de entry.
struct WidgetInfo {
    var naam = ""
    var getal = "–"
    var eenheid = "cm NAP"
    /// Opgeteld bij elke getoonde hoogte: NAP boven ALAT als de hoogte t.o.v. ALAT aan staat, anders 0.
    var verschuif = 0
    var getalKleur = Theme.meas
    /// Naam van de gehaalde grens van Rijkswaterstaat, of nil. Dan staat er ook een driehoekje bij:
    /// de kleur van het getal alleen is niet genoeg.
    var grens: String?
    var trend = ""
    var trendKleur = Theme.stn
    var trendZin = ""
    var gemeten = ""
    var gemetenKleur = Theme.dim
    var hw = WaterData.Tide()
    var lw = WaterData.Tide()
    var heeftGetij: Bool { hw.valid || lw.valid }

    init(_ e: WaterEntry) {
        naam = e.station?.naam ?? L("Waterstand")
        let alat = Alat.aanInWidgets ? Alat.offset(e.station) : nil
        verschuif = alat ?? 0
        eenheid = alat != nil ? "cm ALAT" : e.station?.eenheid ?? "cm NAP"
        guard let d = e.data, d.valid, d.lastSlot >= 0 else { return }
        let v = d.lastMeasurement
        getal = Format.signed(v + verschuif)
        (getalKleur, grens) = WidgetInfo.kleur(v, code: e.station?.code)
        let rate = d.ratePerHour()
        if rate != WaterData.noValue {
            let arrow = rate > 0 ? "\u{2191}" : rate < 0 ? "\u{2193}" : "\u{2192}"
            trend = "\(arrow) " + L("{0} cm/u", abs(rate))
            trendKleur = rate > 0 ? Theme.up : rate < 0 ? Theme.down : Theme.stn
            trendZin = rate > 0 ? L("stijgt {0} cm per uur", rate) : rate < 0 ? L("daalt {0} cm per uur", -rate) : L("gelijk")
        }
        gemeten = L("gemeten {0}", Format.clock(d.lastMeasurementTime))
        // Ouder dan een uur: geel, zoals de status in de app
        if e.now - d.lastMeasurementTime > 3600 { gemetenKleur = Theme.warn }
        let ti = d.shownTides(e.now)
        hw = ti.hw
        lw = ti.lw
        hw.value += verschuif
        lw.value += verschuif
    }

    /// Blauw zoals de meting; voorbij een grens van Rijkswaterstaat in de kleur van die grens.
    static func kleur(_ v: Int, code: String?) -> (Color, String?) {
        guard let g = Grenzen.levels(code) else { return (Theme.meas, nil) }
        for i in stride(from: 3, through: 0, by: -1) {
            if let u = g.upper[i], v >= u { return (Theme.classColors[i], Theme.classNames[i]) }
        }
        if let low = g.low, v < low { return (Theme.low, L("Verlaagde waterstand")) }
        return (Theme.meas, nil)
    }

    /// Alles in één zin voor VoiceOver: meetpunt, waterstand, grens, trend en het volgende hoog- en laagwater.
    var zin: String {
        var s = naam + ". " + L("Waterstand {0} {1}", getal, eenheid)
        if !trendZin.isEmpty { s += ", " + trendZin }
        if let grens { s += ". " + grens }
        if hw.valid { s += ". " + L("Hoogwater om {0}, {1} cm", Format.clock(hw.time), Format.signed(hw.value)) }
        if lw.valid { s += ". " + L("Laagwater om {0}, {1} cm", Format.clock(lw.time), Format.signed(lw.value)) }
        return s
    }
}

private struct Naam: View {
    let tekst: String
    var body: some View {
        Text(tekst)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(Theme.stn)
            .lineLimit(1)
            .truncationMode(.tail)
    }
}

/// "cm NAP": onder HW en LW, of onder het grote getal als het meetpunt geen hoog- en laagwater heeft.
private struct Eenheid: View {
    let info: WidgetInfo
    var body: some View {
        Text(info.eenheid)
            .font(.system(size: 12))
            .foregroundColor(Theme.dim)
    }
}

/// De waterstand, met een driehoekje ervoor als een grens gehaald is.
private struct GrootGetal: View {
    let info: WidgetInfo
    let size: CGFloat
    var body: some View {
        (info.grens != nil
            ? Driehoek.tekst(info).font(.system(size: size * 0.36)) + Text(" ").font(.system(size: size * 0.2)) + Text(info.getal)
            : Text(info.getal))
            .font(.system(size: size, weight: .black))
            .foregroundColor(info.getalKleur)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
    }
}

private enum Driehoek {
    static func tekst(_ i: WidgetInfo) -> Text {
        Text(Image(systemName: "exclamationmark.triangle.fill")).foregroundColor(i.getalKleur)
    }
}

private extension View {
    /// Met gegevens leest VoiceOver de widget als één zin; zonder gegevens de naam en de melding.
    @ViewBuilder
    func alsZin(_ i: WidgetInfo, _ entry: WaterEntry) -> some View {
        if let d = entry.data, d.valid, d.lastSlot >= 0 {
            accessibilityElement(children: .ignore).accessibilityLabel(i.zin)
        } else {
            self
        }
    }
}

private struct Melding: View {
    let tekst: String
    var body: some View {
        Text(tekst)
            .font(.system(size: 12))
            .foregroundColor(Theme.dim)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Klein: waterstand

/// Groot getal en daaronder het volgende hoog- en laagwater, zoals het linkerdeel van de brede
/// widget (zonder trend en meettijd: die zijn in het kleine formaat minder belangrijk).
struct GetalView: View {
    let entry: WaterEntry

    var body: some View {
        let i = WidgetInfo(entry)
        VStack(spacing: 0) {
            Naam(tekst: i.naam)
            if entry.data == nil {
                Melding(tekst: entry.melding ?? L("Ophalen…"))
            } else {
                Spacer(minLength: 0)
                GrootGetal(info: i, size: 54)
                if !i.heeftGetij { Eenheid(info: i) }
                Spacer(minLength: 4)
                VStack(alignment: .leading, spacing: 2) {
                    if i.hw.valid { GetijRegel(wat: L("HW"), t: i.hw) }
                    if i.lw.valid { GetijRegel(wat: L("LW"), t: i.lw) }
                }
                if i.heeftGetij { Eenheid(info: i).padding(.top, 2) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .alsZin(i, entry)
    }
}

/// "HW 01:05 +92" in de stijl van de brede widget.
struct GetijRegel: View {
    let wat: String
    let t: WaterData.Tide

    var body: some View {
        (Text(wat).foregroundColor(Theme.dim)
            + Text(" \(Format.clock(t.time)) ").foregroundColor(Theme.text).fontWeight(.semibold)
            + Text(Format.signed(t.value)).foregroundColor(Theme.leg))
            .font(.system(size: 12.5))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            // Bij weinig hoogte krimpt het grote getal, niet deze regel
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Klein: grafiek

struct KleineGrafiekView: View {
    let entry: WaterEntry

    var body: some View {
        let i = WidgetInfo(entry)
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Naam(tekst: i.naam)
                Spacer(minLength: 4)
                (i.grens != nil ? Driehoek.tekst(i) + Text(" " + i.getal) : Text(i.getal))
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(i.getalKleur)
            }
            if let d = entry.data {
                WidgetGrafiek(data: d, now: entry.now, uren: entry.venster.uren(breed: false), breed: false,
                              getijden: i)
            } else {
                Melding(tekst: entry.melding ?? L("Ophalen…"))
            }
        }
        .alsZin(i, entry)
    }
}

// MARK: - Breed

struct BreedView: View {
    let entry: WaterEntry

    var body: some View {
        let i = WidgetInfo(entry)
        HStack(spacing: 12) {
            // Lage widget (kleine iPhone): kleiner getal, zodat de regels eronder hun grootte houden
            ViewThatFits(in: .vertical) {
                tekst(i, getal: 44, boven: 8)
                tekst(i, getal: 40, boven: 3)
                tekst(i, getal: 32, boven: 0)
                tekst(i, getal: 26, boven: 0)
                tekst(i, getal: 22, boven: 0)
            }
            .frame(width: 112, alignment: .leading)
            if let d = entry.data {
                WidgetGrafiek(data: d, now: entry.now, uren: entry.venster.uren(breed: true), breed: true,
                              getijden: i)
            } else {
                Melding(tekst: entry.melding ?? L("Ophalen…"))
            }
        }
        .alsZin(i, entry)
    }

    private func tekst(_ i: WidgetInfo, getal: CGFloat, boven: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Naam(tekst: i.naam)
            if entry.data != nil {
                GrootGetal(info: i, size: getal)
                    .padding(.top, boven)
                if !i.heeftGetij { Eenheid(info: i) }
                if !i.trend.isEmpty {
                    Text(i.trend)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(i.trendKleur)
                        .padding(.top, 2)
                }
                Spacer(minLength: 4)
                VStack(alignment: .leading, spacing: 2) {
                    if i.hw.valid { GetijRegel(wat: L("HW"), t: i.hw) }
                    if i.lw.valid { GetijRegel(wat: L("LW"), t: i.lw) }
                    if i.heeftGetij { Eenheid(info: i) }
                }
            } else {
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Grafiek

/// Grafiekje van `uren.terug` voor tot `uren.vooruit` na `now`: astronomisch (grijs gestippeld),
/// verwachting (oranje, dun) vanaf de laatste meting en gemeten (blauw), zoals in de app. Links een
/// schaal in cm NAP (of ALAT). Breed: tijdas onder en "HW"/"LW" bij de stipjes; klein: geen tijdas en de
/// hoogte zelf bij de stipjes, zodat je ziet hoe hoog en hoe laag het wordt.
struct WidgetGrafiek: View {
    let data: WaterData
    let now: Int
    let uren: (terug: Int, vooruit: Int)
    let breed: Bool
    let getijden: WidgetInfo

    var body: some View {
        Canvas { ctx, size in
            teken(ctx, size)
        }
    }

    private func teken(_ ctx: GraphicsContext, _ size: CGSize) {
        let d = data
        let van = now - uren.terug * 3600, tot = now + uren.vooruit * 3600
        let slot0 = max(0, (van - d.gridStart) / WaterData.slotSeconds)
        let slot1 = min(WaterData.gridSlots - 1, (tot - d.gridStart + WaterData.slotSeconds - 1) / WaterData.slotSeconds)
        guard slot1 > slot0 else { return }
        let laatste = d.lastSlot

        // Bereik van de y-as uit alle zichtbare waarden
        var lo = Int.max, hi = Int.min
        for s in 0..<WaterData.seriesCount {
            for i in slot0...slot1 {
                let v = d.valueAt(s, i)
                if v == WaterData.noValue { continue }
                lo = min(lo, v)
                hi = max(hi, v)
            }
        }
        guard lo <= hi else { return }
        // Vanaf hier in getoonde waarden (cm ALAT of NAP), zodat de schaal ronde getallen heeft
        let verschuif = getijden.verschuif
        lo += verschuif
        hi += verschuif
        let stap = WidgetGrafiek.stap(hi - lo)
        let yLo = Double((Int(floor(Double(lo) / Double(stap)))) * stap)
        let yHi = Double((Int(ceil(Double(hi) / Double(stap)))) * stap)
        let span = max(yHi - yLo, Double(stap))

        // Ruimte voor de schaal links (breedte van het langste getal) en, in de kleine widget,
        // voor de hoogte boven het HW-stipje en onder het LW-stipje.
        let maxTekens = [Int(yLo), Int(yHi)].map { Format.signed($0).count }.max() ?? 3
        let links: CGFloat = CGFloat(maxTekens) * 5.6 + 5, rechts = size.width - 1
        let boven: CGFloat = breed ? 6 : 13, onder = size.height - (breed ? 14 : 12)
        func x(_ t: Int) -> CGFloat { links + CGFloat(Double(t - van) / Double(tot - van)) * (rechts - links) }
        func y(_ v: Double) -> CGFloat { onder - CGFloat((v - yLo) / span) * (onder - boven) }

        // Rasterlijnen
        var v = yLo
        while v <= yHi + 0.5 {
            var p = Path()
            p.move(to: CGPoint(x: links, y: y(v)))
            p.addLine(to: CGPoint(x: rechts, y: y(v)))
            ctx.stroke(p, with: .color(v == 0 ? Theme.zero : Theme.grid), lineWidth: 1)
            do {
                ctx.draw(Text(Format.signed(Int(v))).font(.system(size: 9, weight: .medium)).foregroundColor(Theme.dim),
                         at: CGPoint(x: links - 4, y: y(v)), anchor: .trailing)
            }
            v += Double(stap)
        }

        func lijn(_ s: Int, _ a: Int, _ b: Int) -> Path {
            var p = Path()
            var open = false
            guard a <= b else { return p }
            for i in a...b {
                let w = d.valueAt(s, i)
                if w == WaterData.noValue { open = false; continue }
                let pt = CGPoint(x: x(d.timeOf(i)), y: y(Double(w + verschuif)))
                if open { p.addLine(to: pt) } else { p.move(to: pt); open = true }
            }
            return p
        }

        ctx.stroke(lijn(WaterData.astronomisch, slot0, slot1), with: .color(Theme.astro),
                   style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [4, 4]))
        let vanaf = laatste >= 0 ? max(slot0, laatste) : slot0
        ctx.stroke(lijn(WaterData.verwachting, vanaf, slot1), with: .color(Theme.fcst),
                   style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        if laatste >= 0 {
            ctx.stroke(lijn(WaterData.meting, slot0, min(slot1, laatste)), with: .color(Theme.meas),
                       style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }

        // Lijn bij nu
        var nu = Path()
        nu.move(to: CGPoint(x: x(now), y: boven))
        nu.addLine(to: CGPoint(x: x(now), y: onder))
        ctx.stroke(nu, with: .color(Theme.leg.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))

        // Punt bij de laatste meting
        if laatste >= 0 && d.lastMeasurementTime >= van {
            let c = CGPoint(x: x(d.lastMeasurementTime), y: y(Double(d.lastMeasurement + verschuif)))
            let r: CGFloat = 3.5
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r - 1.5, y: c.y - r - 1.5, width: 2 * r + 3, height: 2 * r + 3)),
                     with: .color(Theme.bg))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                     with: .color(Theme.meas))
        }

        // Volgend hoog- en laagwater
        for (t, wat) in [(getijden.hw, "HW"), (getijden.lw, "LW")] where t.valid && t.time <= tot {
            let c = CGPoint(x: x(t.time), y: y(Double(t.value)))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 2.5, y: c.y - 2.5, width: 5, height: 5)), with: .color(Theme.fcst))
            let label = breed ? Text(L(wat)).font(.system(size: 9)).foregroundColor(Theme.leg)
                : Text(Format.signed(t.value)).font(.system(size: 10, weight: .semibold)).foregroundColor(Theme.text)
            // Niet buiten de grafiek: dicht bij de rand schuift het label naar binnen
            let lx = min(max(c.x, links + 10), rechts - 10)
            ctx.draw(label, at: CGPoint(x: lx, y: wat == "HW" ? c.y - 4 : c.y + 4),
                     anchor: wat == "HW" ? .bottom : .top)
        }
        if breed {
            let tekst = { (s: String) in Text(s).font(.system(size: 9)).foregroundColor(Theme.dim) }
            let ty = size.height - 1
            let nuTekst = ctx.resolve(tekst(L("nu")))
            let begin = ctx.resolve(tekst(Format.minus + L("{0} u", uren.terug)))
            // Kijkt de grafiek vooral vooruit, dan staat "nu" dicht bij de linkerrand: dan alleen "nu"
            if links + begin.measure(in: size).width + 3 <= x(now) - nuTekst.measure(in: size).width / 2 {
                ctx.draw(begin, at: CGPoint(x: links, y: ty), anchor: .bottomLeading)
            }
            ctx.draw(nuTekst, at: CGPoint(x: x(now), y: ty), anchor: .bottom)
            ctx.draw(tekst("+" + L("{0} u", uren.vooruit)), at: CGPoint(x: rechts, y: ty), anchor: .bottomTrailing)
        }
    }

    /// Stap van de rasterlijnen: 2 tot 4 lijnen over het bereik.
    static func stap(_ bereik: Int) -> Int {
        for s in [10, 25, 50, 100, 200, 500] where bereik <= s * 3 { return s }
        return 1000
    }
}
