import SwiftUI

/// Maan met het verlichte deel (noordelijk halfrond: wassend rechts verlicht).
struct MoonView: View {
    let phase: Double

    var body: some View {
        Canvas { ctx, size in
            let r = min(size.width, size.height) / 2
            let cx = size.width / 2, cy = size.height / 2
            ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)),
                     with: .color(Theme.moonDark))
            // Verlicht deel: halve schijf aan de verlichte kant plus (of min) een halve ellips
            // met breedte r*|cos(2*pi*fase)| voor de terminator.
            let k = cos(2 * Double.pi * phase)
            let waxing = phase < 0.5
            let ex = r * abs(k)
            var path = Path()
            // Halve schijf: rechts (wassend) of links (afnemend), van boven naar beneden
            path.move(to: CGPoint(x: cx, y: cy - r))
            path.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: .degrees(-90),
                        endAngle: .degrees(90), clockwise: !waxing)
            // Terug naar boven langs de terminator (halve ellips met breedte ex)
            let terminatorOnLitSide = k > 0
            let side: CGFloat = (waxing == terminatorOnLitSide) ? 1 : -1  // 1 = rechts van het midden
            let steps = 32
            for i in 0...steps {
                let a = Double.pi * Double(i) / Double(steps)  // 0 = onder, pi = boven
                let x = cx + side * ex * sin(a)
                let y = cy + r * cos(a)
                path.addLine(to: CGPoint(x: x, y: y))
            }
            path.closeSubpath()
            ctx.fill(path, with: .color(Theme.moonLit))
            // Lichte rand, zodat ook een (bijna) nieuwe maan als maan herkenbaar is
            let lw = max(1, r * 0.07)
            ctx.stroke(Path(ellipseIn: CGRect(x: cx - r + lw / 2, y: cy - r + lw / 2,
                                              width: 2 * r - lw, height: 2 * r - lw)),
                       with: .color(Theme.moonLit.opacity(0.45)), lineWidth: lw)
        }
        .accessibilityLabel(Astro.phaseName(phase))
    }
}

/// Getijklok: wijzer op de maanfase, nieuwe maan boven en volle maan onder. Blauw is springtij
/// (1 tot 4 dagen na nieuwe en volle maan), grijs gestreept doodtij (1 tot 4 dagen na een kwartier).
struct TideClockView: View {
    let phase: Double

    var body: some View {
        Canvas { ctx, size in
            let r = min(size.width, size.height) / 2 - 4
            let cx = size.width / 2, cy = size.height / 2
            let perDay = 360.0 / WaterData.synodic
            func pt(_ deg: Double, _ radius: CGFloat) -> CGPoint {
                let a = (deg - 90) * Double.pi / 180
                return CGPoint(x: cx + CGFloat(cos(a)) * radius, y: cy + CGFloat(sin(a)) * radius)
            }
            // Streepjes per dag
            for d in 0..<30 {
                var p = Path()
                p.move(to: pt(Double(d) * perDay, r - 6))
                p.addLine(to: pt(Double(d) * perDay, r))
                ctx.stroke(p, with: .color(Theme.zero), lineWidth: 2)
            }
            // Gekleurde bogen
            let ar = r - 14
            for k in 0..<4 {
                var p = Path()
                let from = Double(k) * 90 + perDay - 90
                p.addArc(center: CGPoint(x: cx, y: cy), radius: ar, startAngle: .degrees(from),
                         endAngle: .degrees(from + 3 * perDay), clockwise: false)
                ctx.stroke(p, with: .color(k % 2 == 0 ? Theme.meas : Theme.astro),
                           style: StrokeStyle(lineWidth: 6, dash: k % 2 == 0 ? [] : [4, 3]))
            }
            // Wijzer
            var hand = Path()
            hand.move(to: CGPoint(x: cx, y: cy))
            hand.addLine(to: pt(phase * 360, r - 20))
            ctx.stroke(hand, with: .color(Theme.text), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 5, y: cy - 5, width: 10, height: 10)), with: .color(Theme.text))
        }
    }
}

/// Staafjes met het getijverschil per dag, van vandaag tot ruim drie weken vooruit, met een
/// streepjeslijn op het gemiddelde. Vandaag wit, de springtijdag blauw, de doodtijdag grijs.
struct RangeBarsView: View {
    let info: GetijMaand.Info

    var body: some View {
        Canvas { ctx, size in
            let first = info.today
            let last = min(info.ranges.count - 1, info.today + 27)
            guard last > first else { return }
            let known = info.ranges[first...last].compactMap { $0 } + [info.mean]
            let hi = Double(known.max() ?? 1), lo = Double(known.min() ?? 0)
            // Onderkant net onder het kleinste verschil, zodat het verloop goed te zien is
            let base = max(0, lo - (hi - lo) * 0.6 - 1)
            let n = last - first + 1
            let w = size.width / CGFloat(n)
            let labelH: CGFloat = 16
            let h = size.height - labelH
            func y(_ v: Double) -> CGFloat { h - CGFloat((v - base) / (hi - base)) * (h - 4) }
            for k in 0..<n {
                let i = first + k
                guard let r = info.ranges[i] else { continue }
                let color: Color = i == info.today ? Theme.text
                    : i == info.spring ? Theme.meas
                    : i == info.neap ? Theme.astro
                    : Theme.zero
                let top = y(Double(r))
                ctx.fill(Path(CGRect(x: CGFloat(k) * w + w * 0.15, y: top, width: w * 0.7, height: h - top)),
                         with: .color(color))
            }
            var mean = Path()
            mean.move(to: CGPoint(x: 0, y: y(Double(info.mean))))
            mean.addLine(to: CGPoint(x: size.width, y: y(Double(info.mean))))
            ctx.stroke(mean, with: .color(Theme.leg.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            // Onder elke maandag (en vandaag) de datum
            for k in 0..<n {
                let i = first + k
                let t = info.dayStarts[i] + 12 * 3600
                let cal = Calendar.current
                let date = Date(timeIntervalSince1970: TimeInterval(t))
                guard k == 0 || cal.component(.weekday, from: date) == 2 else { continue }
                if k > 0 && k < 3 { continue }  // niet over "nu" heen
                let label = k == 0 ? L("nu") : "\(cal.component(.day, from: date))"
                // "nu" begint bij het eerste staafje (gecentreerd valt het links van het scherm af)
                ctx.draw(Text(label).font(.system(size: 11)).foregroundColor(Theme.dim),
                         at: CGPoint(x: k == 0 ? w * 0.15 : CGFloat(k) * w + w / 2, y: size.height - labelH / 2),
                         anchor: k == 0 ? .leading : .center)
            }
        }
        .accessibilityLabel(L("Getijverschil per dag, de komende vier weken"))
    }
}
