import Foundation

/// Waterstanden op een vast raster van 10 minuten rond "nu", en de berekeningen daarop
/// (hoog- en laagwater, agger, trend, grenzen, maan). Zelfde logica als WaterData.java van
/// de Android-app en src/waterdata.cpp van de ESP32-firmware.
final class WaterData {
    static let slotSeconds = 600
    static let slotsPerHour = 3600 / slotSeconds
    static let maxHours = 48
    static let fetchHoursAhead = 48
    static let nowSlot = maxHours * slotsPerHour
    static let gridSlots = nowSlot + fetchHoursAhead * slotsPerHour + 1
    static let noValue = Int.min

    static let meting = 0, verwachting = 1, astronomisch = 2, seriesCount = 3

    /// UTC epoch-seconden van slot 0.
    private(set) var gridStart: Int
    /// Moment van ophalen.
    private(set) var fetchedAt: Int
    var values: [[Int]]
    private(set) var lastMeasurementTime = 0
    private(set) var lastMeasurement = WaterData.noValue
    var valid = false
    /// Moment waarop alle reeksen volledig zijn opgehaald (0 = nooit); daarna alleen het nieuwe stuk.
    var fullFetchAt = 0
    /// Meetpunt waarvan het astronomisch getij komt als het eigen meetpunt het niet levert, of nil.
    var astroFrom: Stations.Station?

    init(now: Int) {
        gridStart = (now / WaterData.slotSeconds) * WaterData.slotSeconds - WaterData.nowSlot * WaterData.slotSeconds
        fetchedAt = now
        values = Array(repeating: Array(repeating: WaterData.noValue, count: WaterData.gridSlots),
                       count: WaterData.seriesCount)
    }

    var gridEnd: Int { gridStart + (WaterData.gridSlots - 1) * WaterData.slotSeconds }

    /// Kopie op een raster rond een nieuw "nu": alle bekende waarden schuiven mee, wat buiten het
    /// nieuwe raster valt vervalt. Voor verversen (alleen het nieuwe stuk ophalen) en de cache.
    static func rebase(_ prev: WaterData, now: Int) -> WaterData {
        let d = WaterData(now: now)
        let shift = prev.gridStart - d.gridStart
        if shift % slotSeconds == 0 {
            // Snelle weg: hele slots verschuiven (bij een heel raster verschil of meer blijft niets over)
            let k = shift / slotSeconds
            if abs(k) < gridSlots {
                let from = max(0, -k), to = min(gridSlots, gridSlots - k)
                for s in 0..<seriesCount {
                    d.values[s].replaceSubrange((from + k)..<(to + k), with: prev.values[s][from..<to])
                }
            }
        } else {
            for s in 0..<seriesCount {
                for i in 0..<gridSlots where prev.values[s][i] != noValue {
                    d.put(s, prev.timeOf(i), Double(prev.values[s][i]))
                }
            }
        }
        if prev.lastMeasurement != noValue && prev.lastMeasurementTime >= d.gridStart
            && prev.lastMeasurementTime <= d.gridEnd {
            d.lastMeasurementTime = prev.lastMeasurementTime
            d.lastMeasurement = prev.lastMeasurement
        }
        d.fullFetchAt = prev.fullFetchAt
        d.astroFrom = prev.astroFrom
        d.valid = prev.valid
        return d
    }

    /// Vult reeksen die in dit antwoord helemaal ontbreken aan met wat al bekend was. Een leeg antwoord bij
    /// een storing wist zo de grafiek en de ingeplande meldingen niet. Geeft terug of er iets is aangevuld.
    @discardableResult
    func vulAan(_ prev: WaterData?) -> Bool {
        guard let prev, prev.valid else { return false }
        let oud = WaterData.rebase(prev, now: fetchedAt)
        var aangevuld = false
        for s in 0..<WaterData.seriesCount where !hasSeries(s) && oud.hasSeries(s) {
            values[s] = oud.values[s]
            aangevuld = true
            if s == WaterData.meting {
                lastMeasurement = oud.lastMeasurement
                lastMeasurementTime = oud.lastMeasurementTime
            } else if s == WaterData.astronomisch {
                astroFrom = oud.astroFrom
            }
        }
        return aangevuld
    }

    func timeOf(_ slot: Int) -> Int { gridStart + slot * WaterData.slotSeconds }

    /// Zet een waarde op het juiste slot; false als het tijdstip buiten het raster valt.
    @discardableResult
    func put(_ series: Int, _ t: Int, _ value: Double) -> Bool {
        // Rijkswaterstaat gebruikt grote getallen (bijv. 999999999) voor ontbrekende waarden. Niet
        // krapper dan 1 km: Epen Geul Cottessen ligt rond 11980 cm NAP.
        if value.isNaN || value > 100000 || value < -100000 { return false }
        let offset = t - gridStart
        if offset < 0 { return false }
        let slot = (offset + WaterData.slotSeconds / 2) / WaterData.slotSeconds
        if slot >= WaterData.gridSlots { return false }
        let v = Int(value.rounded())
        values[series][slot] = v
        if series == WaterData.meting && t >= lastMeasurementTime {
            lastMeasurementTime = t
            lastMeasurement = v
        }
        return true
    }

    /// Of er minstens een waarde van deze reeks is.
    func hasSeries(_ series: Int) -> Bool {
        values[series].contains { $0 != WaterData.noValue }
    }

    func valueAt(_ series: Int, _ slot: Int) -> Int {
        if slot < 0 || slot >= WaterData.gridSlots { return WaterData.noValue }
        return values[series][slot]
    }

    /// Gemeten waarde op dit slot; ontbreekt die (gat in de reeks), dan de dichtstbijzijnde
    /// meting binnen 20 minuten. noValue als er daar geen is.
    func measuredAt(_ slot: Int) -> Int {
        for d in [0, -1, 1, -2, 2] {
            let v = valueAt(WaterData.meting, slot + d)
            if v != WaterData.noValue { return v }
        }
        return WaterData.noValue
    }

    /// Ligt dit slot in het gemeten verleden (op of voor de laatste meting)?
    func isMeasuredPast(_ slot: Int) -> Bool {
        let last = lastSlot
        return last >= 0 && slot <= last
    }

    /// Slot van de laatste meting, of -1.
    var lastSlot: Int {
        if lastMeasurement == WaterData.noValue { return -1 }
        return (lastMeasurementTime - gridStart + WaterData.slotSeconds / 2) / WaterData.slotSeconds
    }

    // MARK: - Tijd

    private static func daysFromCivil(_ y0: Int, _ m: Int, _ d: Int) -> Int {
        let y = y0 - (m <= 2 ? 1 : 0)
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    /// "2026-12-02T12:40:00.000+01:00" -> UTC epoch-seconden, of nil bij een ongeldig formaat.
    static func parseIsoTime(_ str: String) -> Int? {
        let s = Array(str.utf8)
        func num(_ from: Int, _ len: Int) -> Int? {
            guard from + len <= s.count else { return nil }
            var v = 0
            for i in from..<(from + len) {
                let c = s[i]
                guard c >= 48 && c <= 57 else { return nil }
                v = v * 10 + Int(c - 48)
            }
            return v
        }
        guard s.count >= 20, s[4] == UInt8(ascii: "-"), s[7] == UInt8(ascii: "-"), s[10] == UInt8(ascii: "T"),
              let y = num(0, 4), let mo = num(5, 2), let d = num(8, 2),
              let h = num(11, 2), let mi = num(14, 2), let sec = num(17, 2) else { return nil }
        var p = 19
        if p < s.count && s[p] == UInt8(ascii: ".") {
            p += 1
            while p < s.count && s[p] >= 48 && s[p] <= 57 { p += 1 }
        }
        guard p < s.count else { return nil }
        var offset = 0
        let c = s[p]
        if c == UInt8(ascii: "Z") {
            // UTC
        } else if c == UInt8(ascii: "+") || c == UInt8(ascii: "-") {
            let sign = c == UInt8(ascii: "-") ? -1 : 1
            let rest = Array(s[(p + 1)...].filter { $0 != UInt8(ascii: ":") })
            guard rest.count >= 4 else { return nil }
            func dig(_ i: Int) -> Int? { rest[i] >= 48 && rest[i] <= 57 ? Int(rest[i] - 48) : nil }
            guard let a = dig(0), let b = dig(1), let e = dig(2), let f = dig(3) else { return nil }
            offset = sign * ((a * 10 + b) * 3600 + (e * 10 + f) * 60)
        } else {
            return nil
        }
        if mo < 1 || mo > 12 || d < 1 || d > 31 || h > 23 || mi > 59 || sec > 60 { return nil }
        return daysFromCivil(y, mo, d) * 86400 + h * 3600 + mi * 60 + sec - offset
    }

    /// UTC epoch -> "2026-12-02T11:40:00.000+00:00" (formaat dat de API accepteert).
    static func formatIsoTime(_ t: Int) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second],
                                   from: Date(timeIntervalSince1970: TimeInterval(t)))
        return String(format: "%04d-%02d-%02dT%02d:%02d:%02d.000+00:00",
                      c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    // MARK: - Hoog- en laagwater

    struct Tide {
        var valid = false
        var time = 0
        var value = 0

        init() {}

        init(_ time: Int, _ value: Int) {
            valid = true
            self.time = time
            self.value = value
        }
    }

    struct TideInfo {
        var hw = Tide()
        var lw = Tide()
        var agger = false
        var lw2 = Tide()
        /// Uit de verwachting; false = te weinig verwachting, dan uit het astronomisch getij.
        var verwacht = false
    }

    private static func plateauEnd(_ v: [Int], _ n: Int, _ i: Int) -> Int {
        var k = i
        while k + 1 < n && v[k + 1] == v[i] { k += 1 }
        return k
    }

    // Zie waterdata.cpp: extreem aan het begin van een plateau, geeft het middelste slot of -1.
    private static func extremeAt(_ v: [Int], _ n: Int, _ i: Int, _ w: Int, _ high: Bool, _ mid: Int, _ drop: Int) -> Int {
        let nv = WaterData.noValue
        if v[i] == nv { return -1 }
        if i > 0 && v[i - 1] == v[i] { return -1 }
        let k = plateauEnd(v, n, i)
        if i < 1 || k >= n - 1 { return -1 }
        if v[i - 1] == nv || v[k + 1] == nv { return -1 }
        if high ? !(v[i - 1] < v[i] && v[k + 1] < v[i]) : !(v[i - 1] > v[i] && v[k + 1] > v[i]) { return -1 }
        for j in (i - w)...(k + w) {
            if j < 0 || j >= n || v[j] == nv { continue }
            if high ? v[j] > v[i] : v[j] < v[i] { return -1 }
        }
        // Aan de goede kant van het midden, of duidelijk hoger (lager) dan het water ervoor en erna.
        // Dat laatste vangt een lage, vlakke top zoals bij Den Helder (+7 terwijl het midden hoger ligt).
        if high ? v[i] <= mid : v[i] >= mid {
            if !prominent(v, n, i, k, high, drop) { return -1 }
        }
        return (i + k) / 2
    }

    /// Zakt (stijgt) het water binnen 6 uur voor en na het plateau i...k minstens `drop` cm?
    private static func prominent(_ v: [Int], _ n: Int, _ i: Int, _ k: Int, _ high: Bool, _ drop: Int) -> Bool {
        let span = 6 * WaterData.slotsPerHour, nv = WaterData.noValue
        var left = Int.min, right = Int.min
        for j in max(0, i - span)..<i where v[j] != nv { left = max(left, high ? v[i] - v[j] : v[j] - v[i]) }
        if k + 1 <= min(n - 1, k + span) {
            for j in (k + 1)...min(n - 1, k + span) where v[j] != nv { right = max(right, high ? v[i] - v[j] : v[j] - v[i]) }
        }
        return left >= drop && right >= drop
    }

    /// Hoog- en laagwater om te tonen: alleen bij een meetpunt met astronomisch getij.
    /// Een rivier zonder getij (Venlo, Lobith) zou anders rimpels van een paar cm als HW/LW tonen.
    func shownTides(_ now: Int) -> TideInfo {
        hasSeries(WaterData.astronomisch) ? nextTides(now) : TideInfo()
    }

    /// Eerstvolgend hoog- en laagwater na `now`, uit de verwachting (of het astronomisch getij).
    func nextTides(_ now: Int) -> TideInfo {
        var info = TideInfo()
        let n = WaterData.gridSlots, sph = WaterData.slotsPerHour, nv = WaterData.noValue
        var v = values[WaterData.verwachting]
        // Verwachting alleen gebruiken als die de komende 24 uur grotendeels dekt (zoals op de firmware)
        let window = min(n - WaterData.nowSlot, 24 * sph)
        var filled = 0
        for i in WaterData.nowSlot..<(WaterData.nowSlot + window) where v[i] != nv { filled += 1 }
        info.verwacht = filled >= window / 2
        if !info.verwacht { v = values[WaterData.astronomisch] }

        var lo = Int.max, hi = Int.min + 1
        for x in v where x != nv {
            lo = min(lo, x)
            hi = max(hi, x)
        }
        if lo > hi || hi - lo < 10 { return info }
        let mid = (lo + hi) / 2
        let drop = max(20, (hi - lo) / 4)
        let nowSlot = (now - gridStart) / WaterData.slotSeconds

        var highs: [Int] = []
        for i in 0..<n {
            let x = WaterData.extremeAt(v, n, i, 2 * sph, true, mid, drop)
            if x < 0 { continue }
            if let last = highs.last, x - last < 13 * sph / 2 {
                if v[x] > v[last] { highs[highs.count - 1] = x }
                continue
            }
            highs.append(x)
        }
        if let h = highs.first(where: { $0 > nowSlot }) { info.hw = Tide(timeOf(h), v[h]) }

        var lows: [Int] = []
        for i in 0..<n {
            let x = WaterData.extremeAt(v, n, i, 3, false, mid, drop)
            if x < 0 { continue }
            if let last = lows.last, x - last < sph {
                if v[x] < v[last] { lows[lows.count - 1] = x }
                continue
            }
            lows.append(x)
        }

        for k in 0..<lows.count {
            if lows[k] <= nowSlot || WaterData.ripple(v, lows, highs, k, nowSlot) { continue }
            let i = WaterData.voorbijRimpel(v, lows, highs, k)
            info.lw = Tide(timeOf(i), v[i])
            let pi = WaterData.period(highs, i)
            for m in 0..<lows.count {
                let lm = lows[m]
                if lm == i || WaterData.period(highs, lm) != pi { continue }
                // Een agger: twee laagwaters binnen ongeveer 5 uur, niet twee gewone laagwaters.
                if abs(lm - i) > 5 * sph { continue }
                let a = min(lm, i), b = max(lm, i)
                var bump = Int.min
                for j in a...b where v[j] != nv && v[j] > bump { bump = v[j] }
                let higherLow = max(v[a], v[b])
                if bump - higherLow >= 5 {
                    info.agger = true
                    info.lw2 = Tide(timeOf(lm), v[lm])
                    break
                }
            }
            if !info.agger {
                for m in (k + 1)..<max(k + 1, lows.count) {
                    let lm = lows[m]
                    if WaterData.period(highs, lm) == pi && v[lm] < info.lw.value { info.lw = Tide(timeOf(lm), v[lm]) }
                }
            }
            break
        }
        return info
    }

    /// Is laagwater k maar een rimpel na het echte laagwater? Dan was er in dezelfde periode, hooguit 5 uur
    /// eerder, al een minstens zo laag laagwater, met een bult van minder dan 5 cm ertussen (geen agger).
    private static func ripple(_ v: [Int], _ lows: [Int], _ highs: [Int], _ k: Int, _ nowSlot: Int) -> Bool {
        let i = lows[k]
        for e in lows[..<k] {
            if e > nowSlot || i - e > 5 * slotsPerHour || v[e] > v[i] || period(highs, e) != period(highs, i) { continue }
            let bump = v[e...i].filter { $0 != noValue }.max() ?? v[i]
            if bump - v[i] < 5 { return true }
        }
        return false
    }

    /// Zakt het water na laagwater k nog verder, met een bult van minder dan 5 cm ertussen (geen agger)?
    /// Dan is k maar een rimpel en geldt het laagste punt erna.
    private static func voorbijRimpel(_ v: [Int], _ lows: [Int], _ highs: [Int], _ k: Int) -> Int {
        var i = lows[k]
        for lm in lows[(k + 1)...] {
            if period(highs, lm) != period(highs, i) { break }
            let bump = v[i...lm].filter { $0 != noValue }.max() ?? v[i]
            if bump - v[i] >= 5 { break }
            if v[lm] < v[i] { i = lm }
        }
        return i
    }

    private static func period(_ highs: [Int], _ i: Int) -> Int {
        var p = 0
        while p < highs.count && highs[p] < i { p += 1 }
        return p
    }

    // MARK: - Maan

    /// Maanfase: 0 = nieuw, 0,25 = eerste kwartier, 0,5 = vol, 0,75 = laatste kwartier (Meeus h. 48).
    static func moonPhase(_ t: Int) -> Double {
        let toRad = Double.pi / 180
        let T = (Double(t) / 86400 + 2440587.5 - 2451545.0) / 36525
        let D = 297.8501921 + 445267.1114034 * T
        let M = 357.5291092 + 35999.0502909 * T
        let Mp = 134.9633964 + 477198.8675055 * T
        var i = 180.0 - D - 6.289 * sin(Mp * toRad) + 2.100 * sin(M * toRad)
        i -= 1.274 * sin((2 * D - Mp) * toRad) + 0.658 * sin(2 * D * toRad)
        i -= 0.214 * sin(2 * Mp * toRad) + 0.110 * sin(D * toRad)
        let p = ((180.0 - i) / 360.0).truncatingRemainder(dividingBy: 1)
        return p < 0 ? p + 1 : p
    }

    static func moonIllumination(_ phase: Double) -> Double {
        (1 - cos(2 * Double.pi * phase)) / 2
    }

    static let synodic = 29.530588853

    /// Springtij (+1), doodtij (-1) of daartussen (0).
    static func springNeap(_ t: Int) -> Int {
        let half = moonPhase(t) * synodic
        let sinceSyzygy = half.truncatingRemainder(dividingBy: synodic / 2)
        let sinceQuarter = (half + synodic / 4).truncatingRemainder(dividingBy: synodic / 2)
        if sinceSyzygy >= 1 && sinceSyzygy <= 4 { return 1 }
        if sinceQuarter >= 1 && sinceQuarter <= 4 { return -1 }
        return 0
    }

    // MARK: - Grenzen en trend

    struct Exceedance {
        var active = false, expected = false
        var time = 0
        var peak = Int.min
    }

    /// Eerste moment vanaf de laatste meting waarop meting of verwachting op of boven `level` komt.
    func checkLevel(_ level: Int) -> Exceedance {
        var e = Exceedance()
        if !valid { return e }
        if lastMeasurement != WaterData.noValue && lastMeasurement >= level {
            e.active = true
            e.time = lastMeasurementTime
            e.peak = lastMeasurement
        }
        var start = lastMeasurement != WaterData.noValue
            ? (lastMeasurementTime - gridStart + WaterData.slotSeconds / 2) / WaterData.slotSeconds : WaterData.nowSlot
        if start < 0 { start = 0 }
        if start < WaterData.gridSlots {
            for i in start..<WaterData.gridSlots {
                let v = values[WaterData.verwachting][i]
                if v == WaterData.noValue || v < level { continue }
                if !e.active && !e.expected { e.time = timeOf(i) }
                e.expected = true
                if v > e.peak { e.peak = v }
            }
        }
        return e
    }

    /// Eerste moment vanaf de laatste meting waarop meting of verwachting op of onder `level`
    /// komt (verlaagde waterstand); peak is dan het laagste punt.
    func checkBelow(_ level: Int) -> Exceedance {
        var e = Exceedance()
        if !valid { return e }
        if lastMeasurement != WaterData.noValue && lastMeasurement <= level {
            e.active = true
            e.time = lastMeasurementTime
            e.peak = lastMeasurement
        }
        var start = lastMeasurement != WaterData.noValue
            ? (lastMeasurementTime - gridStart + WaterData.slotSeconds / 2) / WaterData.slotSeconds : WaterData.nowSlot
        if start < 0 { start = 0 }
        if start < WaterData.gridSlots {
            for i in start..<WaterData.gridSlots {
                let v = values[WaterData.verwachting][i]
                if v == WaterData.noValue || v > level { continue }
                if !e.active && !e.expected {
                    e.time = timeOf(i)
                    e.peak = v
                }
                e.expected = true
                if v < e.peak { e.peak = v }
            }
        }
        return e
    }

    /// Verandering in cm per uur van de meting, of noValue.
    func ratePerHour() -> Int {
        let last = lastSlot
        if last < 0 { return WaterData.noValue }
        let prev = valueAt(WaterData.meting, last - WaterData.slotsPerHour)
        if prev == WaterData.noValue { return WaterData.noValue }
        return lastMeasurement - prev
    }
}
