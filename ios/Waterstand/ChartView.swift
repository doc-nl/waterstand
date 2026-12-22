import SwiftUI
import UIKit

/// Grafiek met meting (blauw, dik, vervaagd vlak eronder), verwachting (koraalrood, lange strepen)
/// en astronomisch getij (grijs, gestippeld). Opmaak zoals op het ronde scherm van de firmware.
///
/// Bediening (zoals de 4.3B): één vinger = de cursorlijn verslepen (tot aan de randen), het
/// grote getal loopt mee; twee vingers = knijpen om te zoomen (1 tot 96 uur) en samen opzij om
/// te schuiven; dubbeltik of de knop "Nu" = terug naar het standaardvenster; lang drukken =
/// instellingen.
struct ChartView: View {
    @EnvironmentObject private var model: AppModel

    // Bereik van de y-as: tijdens het slepen of knijpen alleen ruimer, daarna vloeiend passend
    @State private var lo = -100.0
    @State private var hi = 100.0
    @State private var rangeSet = false
    @State private var touching = false

    var body: some View {
        GeometryReader { geo in
            let shift = Double(model.displayShift)
            let plot = ChartLayout(size: geo.size, maxAbs: max(abs(lo + shift), abs(hi + shift)))
            ChartCanvas(data: model.shown, lo: lo, hi: hi, viewFrom: model.viewFrom, viewTo: model.viewTo,
                        cursorSlot: model.cursorLineSlot, levelLines: model.levelLines,
                        activeLevel: model.warning.active ? model.warning.level : nil,
                        activeLow: model.warning.low, activeColor: model.warning.color,
                        shift: model.displayShift, layout: plot)
                .overlay {
                    TouchSurface { event in handle(event, plot) }
                }
                // Alleen de grafiek zelf is één element; de knop Nu blijft los te vinden voor
                // VoiceOver en Stembediening
                .grafiekToegankelijk(model)
                .overlay(alignment: .topTrailing) {
                    if model.showNow {
                        Button {
                            model.resetView()
                        } label: {
                            Text("\u{21BA} " + L("Nu"))
                                .font(.hoofd(13, weight: .medium))
                                .foregroundColor(Theme.meas)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(Color(hex: 0x142838, alpha: 0.88)))
                        }
                        .padding(.top, plot.top + 4)
                        .padding(.trailing, geo.size.width - plot.right + 4)
                        .accessibilityLabel(L("Terug naar nu"))
                        .accessibilityInputLabels([L("Nu"), L("Terug naar nu")])
                    }
                }
        }
        .onAppear { settle(animated: false) }
        .onChange(of: model.dataVersion) { settle(animated: rangeSet) }
        .onChange(of: model.viewFrom) { viewChanged() }
        .onChange(of: model.viewTo) { viewChanged() }
        .onChange(of: model.levelLines) { settle(animated: true) }
    }

    // MARK: - Bereik van de y-as

    private func target() -> (Double, Double) {
        let d = model.shown
        let sph = Double(WaterData.slotsPerHour)
        var l = Int.max, h = Int.min
        if d.valid {
            let a = max(0, Int((Double(WaterData.nowSlot) + model.viewFrom * sph).rounded(.down)))
            let b = min(WaterData.gridSlots - 1, Int((Double(WaterData.nowSlot) + model.viewTo * sph).rounded(.up)))
            if a <= b {
                for s in 0..<WaterData.seriesCount {
                    for i in a...b {
                        let v = d.values[s][i]
                        if v == WaterData.noValue { continue }
                        l = min(l, v)
                        h = max(h, v)
                    }
                }
            }
        }
        if l > h {
            l = -100
            h = 100
        }
        // Een gehaalde grens en een eigen niveau altijd in beeld
        let w = model.warning
        if w.active {
            l = min(l, w.level)
            h = max(h, w.level)
        }
        for line in model.levelLines where line.always {
            l = min(l, line.value)
            h = max(h, line.value)
        }
        var tLo = Double(l) - 15, tHi = Double(h) + 15
        if tHi - tLo < 60 {
            let mid = (tLo + tHi) / 2
            tLo = mid - 30
            tHi = mid + 30
        }
        return (tLo, tHi)
    }

    private func settle(animated: Bool) {
        let (tLo, tHi) = target()
        // Verminder beweging: de schaal springt meteen naar het nieuwe bereik
        if animated && !UIAccessibility.isReduceMotionEnabled {
            withAnimation(.easeOut(duration: 0.4)) {
                lo = tLo
                hi = tHi
            }
        } else {
            lo = tLo
            hi = tHi
        }
        rangeSet = true
    }

    private func viewChanged() {
        if touching {
            let (tLo, tHi) = target()
            lo = min(lo, tLo)
            hi = max(hi, tHi)
        } else {
            settle(animated: true)
        }
    }

    // MARK: - Aanraken

    private func handle(_ e: TouchSurface.Event, _ plot: ChartLayout) {
        switch e {
        case .began:
            touching = true
        case .cursor(let x):
            guard plot.width > 0 else { return }
            let f = max(0, min(1, (x - plot.left) / plot.width))
            model.setCursor(model.viewFrom + Double(f) * (model.viewTo - model.viewFrom))
        case .pinchStart(let midX):
            pinch = PinchStart(span: model.viewTo - model.viewFrom,
                               focusT: model.viewFrom + Double((midX - plot.left) / max(1, plot.width))
                                   * (model.viewTo - model.viewFrom))
        case .pinch(let midX, let scale):
            guard let p = pinch, plot.width > 0, scale > 0 else { return }
            // Het tijdstip onder het midden van de vingers blijft onder dat midden: zo zoomt
            // en schuift de grafiek met twee vingers tegelijk.
            let span = max(AppModel.minSpanH, min(AppModel.maxSpanH, p.span / Double(scale)))
            let f = Double((midX - plot.left) / plot.width)
            model.setViewWindow(from: p.focusT - f * span, span: span)
        case .doubleTap:
            model.resetView()
        case .longPress:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            model.showSettings = true
        case .ended:
            touching = false
            pinch = nil
            settle(animated: true)
        }
    }

    private struct PinchStart {
        let span: Double
        let focusT: Double
    }

    @State private var pinch: PinchStart?
}

/// Vangt de aanrakingen op de grafiek zelf af (zoals de touch-afhandeling van de firmware):
/// één vinger, twee vingers, dubbeltik en lang drukken.
struct TouchSurface: UIViewRepresentable {
    enum Event {
        case began
        case cursor(CGFloat)
        case pinchStart(CGFloat)
        case pinch(CGFloat, CGFloat)  // midden van de vingers, schaal t.o.v. het begin
        case doubleTap
        case longPress
        case ended
    }

    let onEvent: (Event) -> Void

    func makeUIView(context: Context) -> TouchView {
        let v = TouchView()
        v.onEvent = onEvent
        return v
    }

    func updateUIView(_ v: TouchView, context: Context) {
        v.onEvent = onEvent
    }

    final class TouchView: UIView {
        var onEvent: ((Event) -> Void)?

        private enum Kind { case none, drag, pinch, pinchDone, longPressed }
        private var kind = Kind.none
        private var active: [UITouch] = []
        private var start = CGPoint.zero
        private var moved = false
        private var dist0: CGFloat = 1
        private var lastTapEnd: TimeInterval = 0
        private var lastTapPoint = CGPoint.zero
        private var longPressTimer: Timer?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isMultipleTouchEnabled = true
            backgroundColor = .clear
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is niet beschikbaar") }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            let wasEmpty = active.isEmpty
            for t in touches where !active.contains(t) { active.append(t) }
            if wasEmpty {
                kind = .none
                moved = false
                start = active[0].location(in: self)
                onEvent?(.began)
                longPressTimer?.invalidate()
                longPressTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
                    guard let self, self.kind == .none, !self.moved, self.active.count == 1 else { return }
                    self.kind = .longPressed
                    self.onEvent?(.longPress)
                }
            }
            if active.count >= 2 && kind != .pinch {
                longPressTimer?.invalidate()
                kind = .pinch
                moved = true
                let a = active[0].location(in: self), b = active[1].location(in: self)
                dist0 = max(1, hypot(a.x - b.x, a.y - b.y))
                onEvent?(.pinchStart((a.x + b.x) / 2))
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard !active.isEmpty else { return }
            switch kind {
            case .pinch where active.count >= 2:
                let a = active[0].location(in: self), b = active[1].location(in: self)
                let d = max(1, hypot(a.x - b.x, a.y - b.y))
                onEvent?(.pinch((a.x + b.x) / 2, d / dist0))
            case .none, .drag:
                let p = active[0].location(in: self)
                if !moved && hypot(p.x - start.x, p.y - start.y) > 8 {
                    moved = true
                    longPressTimer?.invalidate()
                    kind = .drag
                }
                if kind == .drag { onEvent?(.cursor(p.x)) }
            default:
                break  // na knijpen met één vinger los: niet ineens de cursor verplaatsen
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            finish(touches, cancelled: false)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            finish(touches, cancelled: true)
        }

        private func finish(_ touches: Set<UITouch>, cancelled: Bool) {
            let point = touches.first?.location(in: self) ?? start
            active.removeAll { touches.contains($0) }
            if kind == .pinch && !active.isEmpty { kind = .pinchDone }
            guard active.isEmpty else { return }
            longPressTimer?.invalidate()
            if !cancelled && kind == .none && !moved {
                // Een tik zet de cursor op die plek, zodat slepen niet nodig is (WCAG 2.5.7);
                // een tweede tik binnen 0,3 s vlak bij de eerste is een dubbeltik (terug naar nu)
                let now = Date().timeIntervalSince1970
                if now - lastTapEnd < 0.3 && hypot(point.x - lastTapPoint.x, point.y - lastTapPoint.y) < 40 {
                    lastTapEnd = 0
                    onEvent?(.doubleTap)
                } else {
                    lastTapEnd = now
                    lastTapPoint = point
                    onEvent?(.cursor(point.x))
                }
            }
            kind = .none
            onEvent?(.ended)
        }
    }
}

/// Plek van het tekenvlak binnen de grafiek (ruimte voor de aslabels links en onder).
struct ChartLayout {
    static let labelFont = UIFont.systemFont(ofSize: 12)

    /// Breedte voor labels met zoveel cijfers plus teken (Epen Geul Cottessen: +11975).
    static func width(digits: Int) -> CGFloat {
        (("\u{2212}" + String(repeating: "0", count: max(3, digits))) as NSString)
            .size(withAttributes: [.font: labelFont]).width + 8
    }

    let size: CGSize
    /// Grootste absolute waarde op de y-as; bepaalt hoe breed de labels links zijn.
    var maxAbs: Double = 999
    var left: CGFloat { ChartLayout.width(digits: String(Int(maxAbs.rounded(.up))).count) }
    var right: CGFloat { size.width - 8 }
    var top: CGFloat { 8 }
    var bottom: CGFloat { size.height - ChartLayout.labelFont.lineHeight - 14 }
    var width: CGFloat { max(0, right - left) }
    var height: CGFloat { max(0, bottom - top) }
}

/// Het tekenwerk. Animeerbaar op het bereik van de y-as, zodat de schaal vloeiend meeloopt.
struct ChartCanvas: View, Animatable {
    let data: WaterData
    var lo: Double
    var hi: Double
    let viewFrom: Double
    let viewTo: Double
    let cursorSlot: Int
    let levelLines: [AppModel.LevelLine]
    /// Gehaalde grens: vlak tussen lijn en grens (erboven, of eronder bij de ondergrens) in de kleur van de grens.
    let activeLevel: Int?
    let activeLow: Bool
    let activeColor: Color
    /// Opgeteld bij de labels van de y-as: NAP boven ALAT als de hoogte t.o.v. ALAT getoond wordt.
    var shift = 0
    let layout: ChartLayout

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(lo, hi) }
        set {
            lo = newValue.first
            hi = newValue.second
        }
    }

    var body: some View {
        Canvas { ctx, _ in draw(&ctx) }
    }

    /// "−12 uur", "+1,5 dag", "+2 dagen", "nu" (zie Format.reach).
    static func reach(_ hours: Double) -> String { Format.reach(hours) }

    private func label(_ s: String, _ color: Color = Theme.dim) -> Text {
        Text(s).font(.system(size: 12)).foregroundColor(color)
    }

    private func y(_ v: Int) -> CGFloat {
        layout.top + layout.height - CGFloat((Double(v) - lo) / (hi - lo)) * layout.height
    }

    private func draw(_ ctx: inout GraphicsContext) {
        let sph = WaterData.slotsPerHour
        let first = max(0, Int((Double(WaterData.nowSlot) + viewFrom * Double(sph)).rounded(.down)))
        let lastSlot = min(WaterData.gridSlots - 1, Int((Double(WaterData.nowSlot) + viewTo * Double(sph)).rounded(.up)))
        let count = lastSlot - first + 1
        guard count > 1, hi > lo, layout.width > 0, layout.height > 0 else { return }
        let nowIndex = WaterData.nowSlot - first
        let valid = data.valid
        let left = layout.left, right = layout.right, top = layout.top, bottom = layout.bottom
        let w = layout.width
        let span = viewTo - viewFrom
        let step = hi - lo > 400 ? 100 : hi - lo > 160 ? 50 : 25

        // x van slot-index i (t.o.v. first)
        let x0 = left + CGFloat((Double(first - WaterData.nowSlot) / Double(sph) - viewFrom) / span) * w
        let dx = w / CGFloat(span * Double(sph))
        func x(_ i: Int) -> CGFloat { x0 + CGFloat(i) * dx }

        // Rasterlijnen en labels links
        // In getoonde waarden (cm ALAT of NAP), zodat de labels ronde getallen zijn
        var v = Int(((lo + Double(shift)) / Double(step)).rounded(.up)) * step
        while Double(v - shift) <= hi {
            let yy = y(v - shift)
            var p = Path()
            p.move(to: CGPoint(x: left, y: yy))
            p.addLine(to: CGPoint(x: right, y: yy))
            ctx.stroke(p, with: .color(v == 0 ? Theme.zero : Theme.grid), lineWidth: 0.75)
            ctx.draw(label(Format.signed(v)), at: CGPoint(x: left - 8, y: yy), anchor: .trailing)
            v += step
        }

        // Toekomst iets lichter
        let nowX = x(nowIndex)
        if nowX < right {
            ctx.fill(Path(CGRect(x: max(left, nowX), y: top, width: right - max(left, nowX), height: bottom - top)),
                     with: .color(Color.white.opacity(0.04)))
        }

        var plot = ctx
        plot.clip(to: Path(CGRect(x: left, y: top - 10, width: w, height: bottom - top + 10)))

        func series(_ s: Int, _ from: Int, _ to: Int) -> Path {
            var p = Path()
            var pen = false
            guard from <= to else { return p }
            for i in from...to {
                let val = data.values[s][first + i]
                if val == WaterData.noValue {
                    pen = false
                    continue
                }
                let pt = CGPoint(x: x(i), y: y(val))
                if pen { p.addLine(to: pt) } else { p.move(to: pt) }
                pen = true
            }
            return p
        }

        let roundStyle = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        func stroke(_ c: inout GraphicsContext, _ p: Path, _ color: Color, _ width: CGFloat, dash: [CGFloat] = []) {
            var st = roundStyle
            st.lineWidth = width
            st.dash = dash
            c.stroke(p, with: .color(color), style: st)
        }

        if valid {
            // Grenslijnen: het eigen niveau altijd, grenzen van Rijkswaterstaat alleen binnen bereik
            for line in levelLines where line.always || (Double(line.value) > lo && Double(line.value) < hi) {
                let ly = y(line.value)
                var p = Path()
                p.move(to: CGPoint(x: left, y: ly))
                p.addLine(to: CGPoint(x: right, y: ly))
                let col = line.color.opacity(line.dim ? 0.75 : 1)
                plot.stroke(p, with: .color(col), style: StrokeStyle(lineWidth: line.dim ? 1.5 : 2, dash: [6, 4]))
                let txt = Text(line.text).font(.system(size: 11, weight: .medium)).foregroundColor(line.color)
                if ly - 16 < top {
                    plot.draw(txt, at: CGPoint(x: right - 4, y: ly + 2), anchor: .topTrailing)
                } else {
                    plot.draw(txt, at: CGPoint(x: right - 4, y: ly - 2), anchor: .bottomTrailing)
                }
            }

            // Astronomisch: gestippeld
            plot.stroke(series(WaterData.astronomisch, 0, count - 1), with: .color(Theme.astro),
                        style: StrokeStyle(lineWidth: 2, dash: [5, 5]))

            // Verwachting in lange strepen: verleden dunner en doorschijnend, toekomst vol
            let nowI = max(0, min(count - 1, nowIndex))
            if nowIndex > 0 { stroke(&plot, series(WaterData.verwachting, 0, nowI), Theme.fcst.opacity(0.6), 2, dash: Lijn.verwacht) }
            if nowIndex < count - 1 { stroke(&plot, series(WaterData.verwachting, nowI, count - 1), Theme.fcst, 3, dash: Lijn.verwacht) }

            // Meting met vervaagd vlak
            var area = Path()
            var startX: CGFloat = 0, lastX: CGFloat = 0
            var open = false
            for i in 0..<count {
                let val = data.values[WaterData.meting][first + i]
                if val == WaterData.noValue {
                    if open {
                        area.addLine(to: CGPoint(x: lastX, y: bottom))
                        area.addLine(to: CGPoint(x: startX, y: bottom))
                        area.closeSubpath()
                        open = false
                    }
                    continue
                }
                let pt = CGPoint(x: x(i), y: y(val))
                if !open {
                    area.move(to: pt)
                    startX = pt.x
                    open = true
                } else {
                    area.addLine(to: pt)
                }
                lastX = pt.x
            }
            if open {
                area.addLine(to: CGPoint(x: lastX, y: bottom))
                area.addLine(to: CGPoint(x: startX, y: bottom))
                area.closeSubpath()
            }
            plot.fill(area, with: .linearGradient(Gradient(colors: [Theme.meas.opacity(0.35), Theme.meas.opacity(0)]),
                                                  startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom)))
            let meting = series(WaterData.meting, 0, count - 1)
            stroke(&plot, meting, Theme.meas, 4)

            // Voorbij de gehaalde grens: de lijnen houden hun eigen kleur (blauw = gemeten,
            // oranje = verwachting) en het vlak tussen lijn en grens krijgt de kleur van de grens.
            // Zo blijft zichtbaar welke lijn het is, en waar hij de grens passeert.
            if let lvl = activeLevel {
                let ly = y(lvl)
                func band(_ s: Int, _ from: Int, _ to: Int) -> Path {
                    var p = Path()
                    guard from <= to else { return p }
                    var open = false, lastX: CGFloat = 0
                    for i in from...to {
                        let val = data.values[s][first + i]
                        if val == WaterData.noValue {
                            if open { p.addLine(to: CGPoint(x: lastX, y: ly)); p.closeSubpath(); open = false }
                            continue
                        }
                        let pt = CGPoint(x: x(i), y: y(val))
                        if !open { p.move(to: CGPoint(x: pt.x, y: ly)); open = true }
                        p.addLine(to: pt)
                        lastX = pt.x
                    }
                    if open { p.addLine(to: CGPoint(x: lastX, y: ly)); p.closeSubpath() }
                    return p
                }
                var beyond = plot
                beyond.clip(to: Path(activeLow
                    ? CGRect(x: left, y: ly, width: w, height: max(0, bottom + 4 - ly))
                    : CGRect(x: left, y: top - 4, width: w, height: max(0, ly - (top - 4)))))
                let fill = GraphicsContext.Shading.color(activeColor.opacity(0.45))
                beyond.fill(band(WaterData.meting, 0, count - 1), with: fill)
                if nowIndex < count - 1 {
                    beyond.fill(band(WaterData.verwachting, max(0, nowIndex), count - 1), with: fill)
                    stroke(&beyond, series(WaterData.verwachting, max(0, nowIndex), count - 1), Theme.fcst, 3, dash: Lijn.verwacht)
                }
                stroke(&beyond, meting, Theme.meas, 4)
            }
        }

        // Stippellijn op "nu"
        if nowX >= left && nowX <= right {
            var p = Path()
            p.move(to: CGPoint(x: nowX, y: top - 4))
            p.addLine(to: CGPoint(x: nowX, y: bottom))
            plot.stroke(p, with: .color(Theme.text.opacity(0.5)), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
        }

        // Punt op de laatste meting
        if valid {
            let last = data.lastSlot
            if last >= first && last < first + count {
                let c = CGPoint(x: x(last - first), y: y(data.lastMeasurement))
                plot.fill(Path(ellipseIn: CGRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18)),
                          with: .color(Theme.meas.opacity(0.25)))
                plot.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(Theme.text))
            }
        }

        // Cursor: lijn met punten op de reeksen; het getal en de legenda horen hierbij
        if valid && cursorSlot >= 0 {
            let cx = x(cursorSlot - first)
            var p = Path()
            p.move(to: CGPoint(x: cx, y: top - 4))
            p.addLine(to: CGPoint(x: cx, y: bottom))
            plot.stroke(p, with: .color(Theme.text.opacity(0.8)), lineWidth: 1.5)
            let cols = [Theme.meas, Theme.fcst, Theme.astro]
            // In het gemeten verleden geen punt op de verwachting: daar geldt de meting
            let measured = data.isMeasuredPast(cursorSlot) && data.measuredAt(cursorSlot) != WaterData.noValue
            for s in stride(from: WaterData.seriesCount - 1, through: 0, by: -1) {
                if s == WaterData.verwachting && measured { continue }
                let val = s == WaterData.meting ? data.measuredAt(cursorSlot) : data.valueAt(s, cursorSlot)
                if val == WaterData.noValue { continue }
                let cy = y(val)
                plot.fill(Path(ellipseIn: CGRect(x: cx - 4.5, y: cy - 4.5, width: 9, height: 9)), with: .color(cols[s]))
            }
        }

        // Schaal aan de zijkanten: hoe ver de grafiek terug en vooruit reikt ("−12 uur")
        var edgeRoom: [CGFloat] = [14, 14]
        if valid {
            for k in 0..<2 {
                let txt = ChartCanvas.reach(k == 0 ? viewFrom : viewTo)
                let tw = (txt as NSString).size(withAttributes: [.font: ChartLayout.labelFont]).width
                edgeRoom[k] = tw + 22  // geen uurlabel er vlak naast
                ctx.draw(label(txt, Theme.leg), at: CGPoint(x: k == 0 ? left - 4 : right + 4, y: bottom + 8),
                         anchor: k == 0 ? .topLeading : .topTrailing)
            }
        }

        // Uurlabels onder de grafiek
        if valid {
            // Kleinste stap (in uren) waarbij de labels elkaar niet raken
            let perHour = w / CGFloat(span)
            let need = ("00:00" as NSString).size(withAttributes: [.font: ChartLayout.labelFont]).width * 1.6
            let hourStep = [1, 2, 3, 4, 6, 8, 12, 24].first { CGFloat($0) * perHour >= need } ?? 24
            let nowT = data.timeOf(WaterData.nowSlot)
            let start = nowT + Int(viewFrom * 3600), end = nowT + Int(viewTo * 3600)
            let showDay = span > 20 || viewFrom < -12 || viewTo > 12
            let cal = Calendar.current
            var t = (start / 3600 + 1) * 3600
            while t <= end {
                defer { t += 3600 }
                let date = Date(timeIntervalSince1970: TimeInterval(t))
                let hour = cal.component(.hour, from: date)
                if hour % hourStep != 0 { continue }
                let lx = left + CGFloat(t - start) * w / CGFloat(end - start)
                if lx < left + edgeRoom[0] || lx > right - edgeRoom[1] { continue }
                var p = Path()
                p.move(to: CGPoint(x: lx, y: bottom))
                p.addLine(to: CGPoint(x: lx, y: bottom + 5))
                ctx.stroke(p, with: .color(Theme.zero), lineWidth: 0.75)
                let txt = hour == 0 && showDay
                    ? "\(Format.weekday(t)) \(cal.component(.day, from: date))" : String(format: "%02d:00", hour)
                ctx.draw(label(txt), at: CGPoint(x: lx, y: bottom + 8), anchor: .top)
            }
        }
    }
}
