import SwiftUI

/// Zon en maan: op- en ondergang, maanfase en getijklok (springtij/doodtij). Tik om terug te gaan.
struct MoonScreen: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let now = model.now
        let phase = WaterData.moonPhase(now)
        let lat = model.hasHome ? model.homeLat : model.station?.lat ?? 52.0
        let lon = model.hasHome ? model.homeLon : model.station?.lon ?? 4.3
        let sn = WaterData.springNeap(now)
        let perDay = 1.0 / WaterData.synodic
        let toSpring = min(daysUntil(phase, perDay), daysUntil(phase, 0.5 + perDay))
        let toNeap = min(daysUntil(phase, 0.25 + perDay), daysUntil(phase, 0.75 + perDay))
        let days = Int((sn > 0 ? toNeap : sn < 0 ? toSpring : min(toSpring, toNeap)).rounded())
        let what = sn > 0 ? "doodtij" : sn < 0 ? "springtij" : (toSpring < toNeap ? "springtij" : "doodtij")

        return ScrollView {
            VStack(spacing: 0) {
                Text("Zon en maan")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Theme.text)
                    .padding(.bottom, 16)
                riseSet("Zon", Astro.sun(now, lat, lon))
                riseSet("Maan", Astro.moon(now, lat, lon))

                HStack(alignment: .top) {
                    VStack(spacing: 0) {
                        MoonView(phase: phase).frame(width: 110, height: 110)
                        Text(Astro.phaseName(phase))
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(Theme.text)
                            .padding(.top, 12)
                            .padding(.bottom, 2)
                        Text("\(Int((WaterData.moonIllumination(phase) * 100).rounded()))% verlicht")
                            .font(.system(size: 14))
                            .foregroundColor(Theme.dim)
                    }
                    .frame(maxWidth: .infinity)
                    VStack(spacing: 0) {
                        Text("nieuw").font(.system(size: 13)).foregroundColor(Theme.dim)
                        TideClockView(phase: phase).frame(width: 140, height: 140)
                        Text("vol").font(.system(size: 13)).foregroundColor(Theme.dim)
                        Text(sn > 0 ? "Springtij" : sn < 0 ? "Doodtij" : (toSpring < toNeap ? "Naar springtij" : "Naar doodtij"))
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(sn > 0 ? Theme.meas : sn < 0 ? Theme.leg : Theme.text)
                            .padding(.top, 10)
                            .padding(.bottom, 2)
                        Text(days <= 1 ? "\(what) over 1 dag" : "\(what) over \(days) dagen")
                            .font(.system(size: 14))
                            .foregroundColor(Theme.dim)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.top, 28)
                .padding(.bottom, 8)

                key(Theme.meas, "springtij (1 tot 4 dagen na nieuwe en volle maan)").padding(.top, 20)
                key(Theme.astro, "doodtij (1 tot 4 dagen na een kwartier)").padding(.top, 6)

                Text("tik om terug te gaan")
                    .font(.system(size: 14))
                    .foregroundColor(Theme.dim)
                    .padding(.top, 32)
            }
            .padding(.horizontal, 16)
            .padding(.top, 32)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.bg.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { dismiss() }
        .preferredColorScheme(.dark)
    }

    private func daysUntil(_ phase: Double, _ target: Double) -> Double {
        var d = target - phase
        if d < 0 { d += 1 }
        return d * WaterData.synodic
    }

    private func riseSet(_ what: String, _ rs: Astro.RiseSet) -> some View {
        (Text(what).foregroundColor(Theme.stn)
            + Text("   op ").foregroundColor(Theme.dim)
            + Text(rs.rise != 0 ? Format.clock(rs.rise) : "\u{2013}").foregroundColor(Theme.text)
            + Text("   onder ").foregroundColor(Theme.dim)
            + Text(rs.set != 0 ? Format.clock(rs.set) : "\u{2013}").foregroundColor(Theme.text))
            .font(.system(size: 17, weight: .medium))
            .padding(.vertical, 4)
    }

    private func key(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            color.frame(width: 16, height: 4)
            Text(text).font(.system(size: 13)).foregroundColor(Theme.dim)
        }
    }
}
