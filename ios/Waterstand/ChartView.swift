import SwiftUI
import UIKit

/// Grafiek met meting (blauw, dik, vervaagd vlak eronder), verwachting (koraalrood) en
/// astronomisch getij (grijs, gestippeld). Opmaak zoals op het ronde scherm van de firmware.
///
/// Bediening (zoals de Android-app): knijpen = traploos zoomen (1 tot 48 uur), slepen = terug
/// of vooruit in de tijd, dubbeltik of de knop "nu" = terug naar het standaardvenster rond nu,
/// tik = volgende vaste zoomstand, lang drukken = instellingen.
struct ChartView: View {
    @EnvironmentObject private var model: AppModel

    // Bereik van de y-as: loopt vloeiend mee, tijdens het slepen alleen ruimer
    @State private var lo = -100.0
    @State private var hi = 100.0
    @State private var rangeSet = false

    // Eigen herkenning van tik, dubbeltik, lang drukken en slepen (zoals GestureDetector op Android)
    @State private var touching = false
    @State private var moved = false
    @State private var pinched = false
    @State private var longPressed = false
    @State private var lastTranslation = CGSize.zero
    @State private var lastMagnification = 1.0
    @State private var longPressTask: Task<Void, Never>?
    @State private var singleTapTask: Task<Void, Never>?
    @State private var lastTapTime = 0.0

    var body: some View {
        GeometryReader { geo in
            let plot = ChartLayout(size: geo.size)
            ChartCanvas(data: model.shown, lo: lo, hi: hi, viewFrom: model.viewFrom, viewTo: model.viewTo,
                        cursorSlot: model.cursorSlot, warnLevel: model.warning.level,
                        warnColor: model.warning.color, layout: plot)
                .contentShape(Rectangle())
                .gesture(dragGesture(plot).simultaneously(with: magnifyGesture(plot)))
                .overlay(alignment: .topTrailing) {
                    if model.isMoved {
                        Button {
                            model.resetView()
                        } label: {
                            Text("\u{21BA} nu")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(Theme.meas)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(Color(hex: 0x142838, alpha: 0.88)))
                        }
                        .padding(.top, plot.top + 4)
                        .padding(.trailing, geo.size.width - plot.right + 4)
                        .accessibilityLabel("Terug naar nu")
                    }
                }
        }
        .accessibilityElement()
        .accessibilityLabel("Grafiek van de waterstand")
        .onAppear { settle(animated: false) }
        .onChange(of: model.dataVersion) { settle(animated: rangeSet) }
        .onChange(of: model.viewFrom) { viewChanged() }
        .onChange(of: model.viewTo) { viewChanged() }
        .onChange(of: model.warning.level) { settle(animated: true) }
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
        let warn = model.warning.level
        if warn != 0 && warn > h { h = warn }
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
        if animated {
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

    // MARK: - Gebaren

    private func dragGesture(_ plot: ChartLayout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if !touching {
                    touching = true
                    moved = false
                    longPressed = false
                    lastTranslation = .zero
                    longPressTask?.cancel()
                    longPressTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 500_000_000)
                        guard !Task.isCancelled, touching, !moved, !pinched else { return }
                        longPressed = true
                        singleTapTask?.cancel()
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        model.showSettings = true
                    }
                }
                if !moved && hypot(v.translation.width, v.translation.height) > 8 {
                    moved = true
                    longPressTask?.cancel()
                }
                guard moved, !pinched, !longPressed, plot.width > 0 else { return }
                let dx = v.translation.width - lastTranslation.width
                lastTranslation = v.translation
                model.panBy(-Double(dx) * (model.viewTo - model.viewFrom) / Double(plot.width))
            }
            .onEnded { _ in
                touching = false
                longPressTask?.cancel()
                let wasTap = !moved && !pinched && !longPressed
                pinched = false
                settle(animated: true)
                guard wasTap else { return }
                let t = Date().timeIntervalSince1970
                if t - lastTapTime < 0.3 {
                    // Dubbeltik: terug naar nu
                    singleTapTask?.cancel()
                    lastTapTime = 0
                    model.resetView()
                } else {
                    lastTapTime = t
                    singleTapTask?.cancel()
                    singleTapTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        guard !Task.isCancelled else { return }
                        model.nextPreset()
                    }
                }
            }
    }

    private func magnifyGesture(_ plot: ChartLayout) -> some Gesture {
        MagnifyGesture()
            .onChanged { v in
                if !pinched {
                    pinched = true
                    lastMagnification = 1
                    longPressTask?.cancel()
                }
                guard plot.width > 0 else { return }
                let factor = Double(v.magnification) / lastMagnification
                lastMagnification = Double(v.magnification)
                let focus = model.viewFrom
                    + Double((v.startLocation.x - plot.left) / plot.width) * (model.viewTo - model.viewFrom)
                model.zoomBy(factor, focus: focus)
            }
            .onEnded { _ in
                lastMagnification = 1
                if !touching { settle(animated: true) }
            }
    }
}

/// Plek van het tekenvlak binnen de grafiek (ruimte voor de aslabels links en onder).
struct ChartLayout {
    static let labelFont = UIFont.systemFont(ofSize: 12)
    static let labelWidth = ("\u{2212}000" as NSString).size(withAttributes: [.font: labelFont]).width + 8

    let size: CGSize
    var left: CGFloat { ChartLayout.labelWidth }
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
    let warnLevel: Int
    let warnColor: Color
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
        var v = Int((lo / Double(step)).rounded(.up)) * step
        while Double(v) <= hi {
            let yy = y(v)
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
        func stroke(_ c: inout GraphicsContext, _ p: Path, _ color: Color, _ width: CGFloat) {
            var st = roundStyle
            st.lineWidth = width
            c.stroke(p, with: .color(color), style: st)
        }

        if valid {
            // Grenslijn
            if warnLevel != 0 {
                var p = Path()
                p.move(to: CGPoint(x: left, y: y(warnLevel)))
                p.addLine(to: CGPoint(x: right, y: y(warnLevel)))
                plot.stroke(p, with: .color(warnColor), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            }

            // Astronomisch: gestippeld
            plot.stroke(series(WaterData.astronomisch, 0, count - 1), with: .color(Theme.astro),
                        style: StrokeStyle(lineWidth: 2, dash: [5, 5]))

            // Verwachting: verleden dunner en doorschijnend, toekomst vol
            let nowI = max(0, min(count - 1, nowIndex))
            if nowIndex > 0 { stroke(&plot, series(WaterData.verwachting, 0, nowI), Theme.fcst.opacity(0.35), 2) }
            if nowIndex < count - 1 { stroke(&plot, series(WaterData.verwachting, nowI, count - 1), Theme.fcst, 3) }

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

            // Stukken boven de grens in de kleur van de grens
            if warnLevel != 0 {
                var above = plot
                above.clip(to: Path(CGRect(x: left, y: top - 4, width: w, height: max(0, y(warnLevel) - (top - 4)))))
                if nowIndex < count - 1 {
                    stroke(&above, series(WaterData.verwachting, max(0, nowIndex), count - 1), warnColor, 3)
                }
                stroke(&above, meting, warnColor, 4)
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
            for s in stride(from: WaterData.seriesCount - 1, through: 0, by: -1) {
                let val = data.valueAt(s, cursorSlot)
                if val == WaterData.noValue { continue }
                let cy = y(val)
                plot.fill(Path(ellipseIn: CGRect(x: cx - 4.5, y: cy - 4.5, width: 9, height: 9)), with: .color(cols[s]))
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
                if lx < left + 14 || lx > right - 14 { continue }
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
