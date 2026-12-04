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
        }
        .accessibilityLabel(Astro.phaseName(phase))
    }
}

/// Getijklok: wijzer op de maanfase, nieuwe maan boven en volle maan onder. Blauw is springtij
/// (1 tot 4 dagen na nieuwe en volle maan), grijs doodtij (1 tot 4 dagen na een kwartier).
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
                ctx.stroke(p, with: .color(k % 2 == 0 ? Theme.meas : Theme.astro), lineWidth: 6)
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
