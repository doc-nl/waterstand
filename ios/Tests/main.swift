// Tests op de Mac (zonder simulator of Xcode-project) voor de logica van de iOS-app: dezelfde
// gevallen als android/test/HostTest.java en LogicTest.java en test/host van de firmware, met echte
// antwoorden van Rijkswaterstaat, plus de rekenregels van de vaarplanner.
// Draaien: ios/test.sh
import Foundation

var failures = 0
var checks = 0

func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok {
        failures += 1
        print("FOUT (regel \(line)): \(what())")
    }
}

let fixtures = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "../android/test/fixtures"
let NOW = 1796211600  // 2026-12-02 11:40 UTC

func iso(_ s: String) -> Int {
    guard let t = WaterData.parseIsoTime(s) else {
        check(false, "tijd \(s)")
        return 0
    }
    return t
}

func load(_ station: String, _ now: Int) -> WaterData {
    let d = WaterData(now: now)
    for s in 0..<WaterData.seriesCount {
        let url = URL(fileURLWithPath: fixtures).appendingPathComponent("\(station)_\(Rws.procesType[s]).json")
        guard let data = try? Data(contentsOf: url) else {
            check(false, "fixture \(url.path) ontbreekt")
            continue
        }
        let n = Rws.storeMeasurements(data, s, d) ?? -1
        check(n > 60, "\(station) \(Rws.procesType[s]): \(n) waarden")
    }
    d.valid = true
    return d
}

// MARK: - Tijd en raster

func testTime() {
    check(WaterData.parseIsoTime("2026-12-02T12:40:00.000+01:00") == NOW, "iso +01:00")
    check(WaterData.parseIsoTime("2026-12-02T11:40:00Z") == NOW, "iso Z")
    check(WaterData.parseIsoTime("2026-07-01T14:00:00.000+02:00") == 1782907200, "iso zomertijd")
    check(WaterData.parseIsoTime("2026-12-02T10:40:00-01:00") == NOW, "iso negatieve offset")
    check(WaterData.parseIsoTime("2026-12-02 12:40") == nil, "iso ongeldig")
    check(WaterData.parseIsoTime("2026-12-02T11:40") == nil, "iso zonder seconden")
    check(WaterData.parseIsoTime("") == nil, "iso leeg")
    check(WaterData.formatIsoTime(NOW) == "2026-12-02T11:40:00.000+00:00", "iso formatteren")
    check(WaterData.parseIsoTime(WaterData.formatIsoTime(NOW)) == NOW, "heen en terug")
}

func testGrid() {
    let g = WaterData(now: NOW + 125)
    check(g.gridStart == NOW - WaterData.nowSlot * WaterData.slotSeconds, "rasterstart")
    check(g.put(WaterData.meting, NOW, 12.4), "put")
    check(g.values[WaterData.meting][WaterData.nowSlot] == 12, "slot nu")
    check(g.lastMeasurement == 12, "laatste meting")
    check(!g.put(WaterData.meting, NOW, 999999999), "ontbrekende waarde")
    check(!g.put(WaterData.verwachting, g.gridStart - 600, 1), "voor raster")
    check(!g.put(WaterData.verwachting, g.gridStart + WaterData.gridSlots * 600, 1), "na raster")
    check(g.put(WaterData.verwachting, g.gridEnd, -3), "laatste slot")
}

// MARK: - Meetpunten en grenzen

func testStations() {
    check(Stations.nearest(51.977, 4.12)?.code == "hoekvanholland", "dichtstbij HvH")
    check(Stations.nearest(53.17, 5.41)?.code == "harlingen.waddenzee", "dichtstbij Harlingen")
    check(Stations.nearest(51.8133, 4.6901)?.code == "dordrecht.oudemaas.benedenmerwede", "dichtstbij Dordrecht")
    check(Stations.find("bestaatniet") == nil && Stations.find(nil) == nil, "onbekend meetpunt")
    check(Stations.nearest(52.2625, 5.474)?.code == "nijkerk.nijkerkernauw", "Nijkerk: meetpunt met verwachting")
    check(Stations.nearest(51.4446, 5.7)?.full == true, "zonder kale meetpunten altijd een vol meetpunt")
    check(Stations.nearest(51.4446, 5.7, includeBare: true)?.full == false, "met kale meetpunten een sluis bij Helmond")
    check(Stations.all.count > 300, "aantal meetpunten")

    var codes = Set<String>()
    for s in Stations.all {
        check(codes.insert(s.code).inserted, "dubbele code \(s.code)")
        check((s.lat > 50.5 && s.lat < 56 && s.lon > 2 && s.lon < 7.3) || (s.lat > 11 && s.lat < 19 && s.lon > -70 && s.lon < -62),
              "buiten Nederland/Noordzee/Caribisch NL: \(s.code)")
        check(!s.naam.isEmpty, "naam leeg: \(s.code)")
        if s.full, let n = Stations.nearest(s.lat, s.lon) {
            check(Stations.distanceKm(s.lat, s.lon, n) < 0.5, "nearest \(s.code)")
        }
    }
    var n = 0
    for (code, g) in Grenzen.all {
        n += 1
        check(Stations.find(code) != nil, "grenzen voor onbekend meetpunt \(code)")
        check(g.count == 5, "vijf grenzen: \(code)")
        guard let lv = Grenzen.levels(code) else { continue }
        let upper = lv.upper.compactMap { $0 }
        check(upper == upper.sorted(), "bovengrenzen oplopend: \(code)")
        if let low = lv.low, let first = upper.first { check(low < first, "ondergrens onder bovengrens: \(code)") }
    }
    check(n > 50, "grenzen voor meer dan 50 meetpunten")
    check(Grenzen.levels("hoekvanholland")?.low == -92, "grenzen HvH verlaagd")
    check(Grenzen.levels("bestaatniet") == nil && Grenzen.levels(nil) == nil, "geen grenzen")
}

// MARK: - Opmaak

func testFormat() {
    check(Format.signed(12) == "+12" && Format.signed(-5) == "\u{2212}5" && Format.signed(0) == "0", "signed")
    check(Format.km(1.46) == "1,5" && Format.km(22.4) == "22", "km")
    check(Format.reach(-12) == "\u{2212}12 uur", "reach -12: \(Format.reach(-12))")
    check(Format.reach(36) == "+1,5 dag", "reach 36: \(Format.reach(36))")
    check(Format.reach(48) == "+2 dagen", "reach 48")
    check(Format.reach(24) == "+1 dag", "reach 24")
    check(Format.reach(0.2) == "nu", "reach nu")
    check(Format.reach(-36) == "\u{2212}1,5 dag", "reach -36: \(Format.reach(-36))")
    check(Format.weekday(NOW) == "wo", "weekdag: \(Format.weekday(NOW))")
}

// MARK: - Getij met echte gegevens

func testRealTides() {
    var now = iso("2026-12-02T14:43:17Z")
    var d = load("hoekvanholland", now)
    check(d.lastMeasurement == -37, "laatste meting -37: \(d.lastMeasurement)")
    check(d.ratePerHour() > 0, "stijgend")
    let low = d.checkBelow(-45)
    check(low.expected && low.peak == -50, "verlaagd onder -45: piek \(low.peak)")
    check(!d.checkBelow(-92).expected && !d.checkBelow(-92).active, "niet onder -92")
    var ti = d.nextTides(now)
    print("  HvH: HW \(Format.clock(ti.hw.time)) \(ti.hw.value)  LW \(Format.clock(ti.lw.time)) \(ti.lw.value)"
          + "  agger \(ti.agger) \(Format.clock(ti.lw2.time))")
    check(ti.hw.valid && Format.clock(ti.hw.time) == "21:10" && ti.hw.value == 141, "HvH HW")
    check(ti.lw.valid && Format.clock(ti.lw.time) == "16:50" && ti.lw.value == -50, "HvH LW")
    check(ti.agger && ti.lw2.valid && Format.clock(ti.lw2.time) == "14:30", "HvH agger")
    check(!WaterData(now: now).nextTides(now).hw.valid, "leeg")

    // Dordrecht: rivier, vlakke bodem tijdens het zakken telt niet als laagwater
    now = iso("2026-12-02T15:24:04Z")
    d = load("dordrecht", now)
    ti = d.nextTides(now)
    print("  Dordrecht: HW \(Format.clock(ti.hw.time)) \(ti.hw.value)  LW \(Format.clock(ti.lw.time)) \(ti.lw.value)")
    check(ti.lw.valid && Format.clock(ti.lw.time) == "19:10" && ti.lw.value == 19, "Dordrecht LW")
    check(ti.hw.valid && Format.clock(ti.hw.time) == "23:10" && ti.hw.value == 92, "Dordrecht HW")
    check(!ti.agger, "Dordrecht geen agger")
}

// MARK: - Kunstmatige gegevens: grenzen, alarm, sinus

func sine() -> WaterData {
    let d = WaterData(now: NOW)
    for i in 0..<WaterData.gridSlots {
        let t = d.timeOf(i)
        let h = Double(t - NOW) / 3600
        d.put(WaterData.verwachting, t, 100 * sin(2 * Double.pi * h / 12))
    }
    for k in -12...0 { d.put(WaterData.meting, NOW + k * 600, 100 * sin(2 * Double.pi * (Double(k) / 6) / 12)) }
    d.valid = true
    return d
}

func testLevels() {
    let d = sine()
    check(d.lastMeasurement == 0, "laatste meting 0: \(d.lastMeasurement)")
    var e = d.checkLevel(90)
    check(!e.active && e.expected && e.peak == 100, "boven 90 verwacht, piek \(e.peak)")
    check(e.time > NOW && e.time < NOW + 3 * 3600, "eerste keer boven 90 binnen 3 uur")
    e = d.checkLevel(0)
    check(e.active && e.time == NOW && e.peak == 100, "nu al op 0")
    e = d.checkLevel(150)
    check(!e.active && !e.expected, "nooit boven 150")
    e = d.checkBelow(-90)
    check(!e.active && e.expected && e.peak == -100, "onder -90, dal \(e.peak)")
    check(e.time > NOW + 6 * 3600 && e.time < NOW + 9 * 3600, "dal na 6 tot 9 uur")
    check(!d.checkBelow(-150).expected, "nooit onder -150")
    let leeg = WaterData(now: NOW)
    check(!leeg.checkLevel(-1000).expected && !leeg.checkBelow(1000).expected, "geen alarm zonder gegevens")
    let r = d.ratePerHour()
    check(r > 40 && r < 60, "stijgsnelheid ~50 cm/u: \(r)")
}

func testSineTides() {
    let d = WaterData(now: NOW)
    for i in WaterData.nowSlot..<WaterData.gridSlots {
        let h = Double(i - WaterData.nowSlot) / 6
        d.put(WaterData.verwachting, d.timeOf(i), 100 * sin(2 * Double.pi * (h - 3) / 12.42))
    }
    d.valid = true
    let ti = d.nextTides(NOW)
    check(ti.hw.valid && ti.lw.valid, "sinus: HW en LW gevonden")
    check(abs(ti.hw.value - 100) <= 1 && abs(ti.lw.value + 100) <= 1, "sinus: +100 en -100")
    check(!ti.agger, "sinus: geen agger")
    check(abs((ti.hw.time - NOW) / 60 - 366) <= 10, "sinus: HW na ~6u06")
    check(!d.shownTides(NOW).hw.valid, "zonder astronomisch geen HW/LW")
    d.put(WaterData.astronomisch, NOW, 0)
    check(d.shownTides(NOW).hw.valid, "met astronomisch wel HW")
}

// MARK: - Inlezen van Rijkswaterstaat

func testParsing() {
    let d = WaterData(now: NOW)
    func store(_ s: String) -> Int? { Rws.storeMeasurements(Data(s.utf8), WaterData.meting, d) }
    check(store("{}") == 0, "leeg antwoord")
    check(store("{\"WaarnemingenLijst\":[]}") == 0, "lege lijst")
    check(store("{\"WaarnemingenLijst\":{\"x\":1}}") == 0, "verkeerd type")
    let body = """
        {"WaarnemingenLijst":[{"MetingenLijst":[
        {"Tijdstip":"2026-12-02T12:40:00.000+01:00","Meetwaarde":{"Waarde_Numeriek":12.4}},
        {"Tijdstip":"2026-12-02T12:50:00.000+01:00","Meetwaarde":{"Waarde_Numeriek":999999999}},
        {"Tijdstip":"kapot","Meetwaarde":{"Waarde_Numeriek":5}},
        {"Tijdstip":"2026-12-02T12:30:00.000+01:00"},
        {"Tijdstip":"2030-01-01T00:00:00Z","Meetwaarde":{"Waarde_Numeriek":5}},
        {"Tijdstip":"2026-12-02T12:20:00.000+01:00","Meetwaarde":{"Waarde_Numeriek":"tekst"}}
        ]}]}
        """
    check(store(body) == 1, "alleen de geldige waarde telt: \(String(describing: store(body)))")
    check(d.lastMeasurement == 12, "laatste meting 12")
    check(store("geen json") == nil, "geen JSON")
    check(store("<html>fout</html>") == nil, "HTML-foutpagina")

    let req = Rws.requestBody("hoekvanholland", WaterData.meting, NOW, NOW + 3600)
    let obj = (try? JSONSerialization.jsonObject(with: req)) as? [String: Any]
    let meta = (obj?["AquoPlusWaarnemingMetadata"] as? [String: Any])?["AquoMetadata"] as? [String: Any]
    check(meta?["ProcesType"] as? String == "meting", "aanvraag: procestype")
    check((meta?["Grootheid"] as? [String: Any])?["Code"] as? String == "WATHTE", "aanvraag: grootheid")
    check((obj?["Locatie"] as? [String: Any])?["Code"] as? String == "hoekvanholland", "aanvraag: locatie")
    check(Rws.urlWaarnemingen.scheme == "https", "Rijkswaterstaat via https")
}

// MARK: - Maan en zon

func testAstro() {
    var t = iso("2026-12-02T15:27:00Z")
    let ill = WaterData.moonIllumination(WaterData.moonPhase(t))
    check(ill > 0.345 && ill < 0.365, "maan 35%: \(ill)")
    let p = WaterData.moonPhase(iso("2026-12-24T01:28:00Z"))
    check(p > 0.47 && p < 0.53 && WaterData.moonIllumination(p) > 0.98, "volle maan")
    let nm = WaterData.moonPhase(iso("2026-12-09T00:52:00Z"))
    check(nm < 0.03 || nm > 0.97, "nieuwe maan")
    t = iso("2026-12-02T15:30:00Z")
    let sun = Astro.sun(t, 51.8133, 4.6901), mn = Astro.moon(t, 51.8133, 4.6901)
    print("  zon \(Format.clock(sun.rise))-\(Format.clock(sun.set))  maan \(Format.clock(mn.rise))-\(Format.clock(mn.set))")
    check(Format.clock(sun.rise).hasPrefix("08:2"), "zon op")
    check(Format.clock(sun.set).hasPrefix("16:3"), "zon onder")
    check(Format.clock(mn.rise).hasPrefix("01:0"), "maan op")
    check(Format.clock(mn.set).hasPrefix("13:3"), "maan onder")
    check(Astro.phaseName(WaterData.moonPhase(t)) == "Laatste kwartier", "fasenaam")
    check(WaterData.springNeap(t) == -1, "doodtij")
    check(WaterData.springNeap(iso("2026-12-26T12:00:00Z")) == 1, "springtij na volle maan")
    check(WaterData.springNeap(iso("2026-12-11T12:00:00Z")) == 1, "springtij na nieuwe maan")
    check(WaterData.springNeap(iso("2026-12-19T12:00:00Z")) == -1, "doodtij na eerste kwartier")
    var s = NOW
    while s < NOW + 40 * 86400 {
        let ph = WaterData.moonPhase(s)
        if ph < 0 || ph >= 1 {
            check(false, "maanfase buiten 0..1: \(ph)")
            break
        }
        s += 3600
    }
}

// MARK: - Vaarplanner

/// Invoer met overal dezelfde stroom (m/s, + = eb) van `from` tot 60 uur later.
func flatInput(_ current: Double, from: Int, level: Double = 0.97) -> Vaarplanner.Input {
    var inp = Vaarplanner.Input()
    var s = Vaarplanner.Series(), l = Vaarplanner.Series()
    var t = from - 3600
    while t <= from + 60 * 3600 {
        s.t.append(t)
        s.v.append(current)
        l.t.append(t)
        l.v.append(level)
        t += 600
    }
    for code in Vaarplanner.stationCodes { inp.current[code] = s }
    inp.level = l
    inp.fetchedAt = from
    return inp
}

func testVaarplannerHelpers() {
    let s = Vaarplanner.Series(t: [0, 600, 1200], v: [0, 1, -1])
    check(s.value(at: 300) == 0.5, "interpolatie midden")
    check(s.value(at: 600) == 1, "interpolatie op punt")
    check(s.value(at: 900) == 0, "interpolatie dalend")
    check(s.value(at: -1) == nil && s.value(at: 1201) == nil, "buiten de reeks")
    check(Vaarplanner.Series().value(at: 0) == nil, "lege reeks")
    check(Vaarplanner.Series(t: [0, 1, 2], v: [0.5, 0.5, -0.5]).ebbSign(default: -1) == 1, "eb positief")
    check(Vaarplanner.Series(t: [0, 1], v: [0.5, -0.5]).ebbSign(default: -1) == -1, "gelijk: standaard")

    check(Vaarplanner.bft(0.2) == 0 && Vaarplanner.bft(0.3) == 1 && Vaarplanner.bft(5.5) == 4, "Beaufort")
    check(Vaarplanner.bft(8.0) == 5 && Vaarplanner.bft(40) == 12, "Beaufort hoog")
    check(Vaarplanner.compass(0) == "N" && Vaarplanner.compass(45) == "NO" && Vaarplanner.compass(350) == "N",
          "kompas noord")
    check(Vaarplanner.compass(200) == "Z" && Vaarplanner.compass(-90) == "W" && Vaarplanner.compass(720) == "N",
          "kompas rond")
    check(Vaarplanner.angleDiff(350, 10) == 20 && Vaarplanner.angleDiff(10, 350) == 20, "hoekverschil over noord")
    check(Vaarplanner.angleDiff(0, 180) == 180 && Vaarplanner.angleDiff(90, 90) == 0, "hoekverschil")
    check(abs(Vaarplanner.routeKm - 14) < 0.01, "route 14 km")

    // Prins Hendrikbrug, plaatselijke tijd (TZ=Europe/Amsterdam)
    check(Vaarplanner.bridgeOperates(iso("2026-12-02T08:00:00Z")), "brug 9:00 bediend")
    check(!Vaarplanner.bridgeOperates(iso("2026-12-02T06:00:00Z")), "brug 7:00 niet")
    check(!Vaarplanner.bridgeOperates(iso("2026-12-02T11:15:00Z")), "brug 12:15 middagpauze")
    check(!Vaarplanner.bridgeOperates(iso("2026-12-02T21:00:00Z")), "brug 22:00 niet")
}

func testVaarplannerTrip() {
    let start = iso("2026-06-15T10:00:00Z")  // zomer, middag: bij daglicht
    let st = Vaarplanner.Settings()  // 10 km/u

    // Stil water: 14 km bij 10 km/u = 84 minuten, beide kanten op
    let still = flatInput(0, from: start)
    let a = Vaarplanner.trip(still, st, .toKil, depart: start)
    let b = Vaarplanner.trip(still, st, .toDordrecht, depart: start)
    check(a != nil && abs(a!.minutes - 84) <= 1, "stil water naar de Kil: \(a?.minutes ?? -1) min")
    check(b != nil && abs(b!.minutes - 84) <= 1, "stil water naar Dordrecht: \(b?.minutes ?? -1) min")
    check(a?.legs.count == 3 && a?.legs.first?.segment.name == "Beneden-Merwede", "drie trajecten, vanaf Dordrecht")
    check(b?.legs.first?.segment.name == "Dordtsche Kil", "terug begint op de Kil")
    if let a { check(a.legs[0].start == a.depart && a.legs[2].end == a.arrive, "trajecten sluiten aan") }

    // Eb van 0,5 m/s: mee naar de Kil, tegen naar Dordrecht
    let ebb = flatInput(0.5, from: start)
    let mee = Vaarplanner.trip(ebb, st, .toKil, depart: start)
    let tegen = Vaarplanner.trip(ebb, st, .toDordrecht, depart: start)
    let meeMin = 14000 / (10 / 3.6 + 0.5) / 60, tegenMin = 14000 / (10 / 3.6 - 0.5) / 60
    check(mee != nil && abs(Double(mee!.minutes) - meeMin) <= 1.5, "stroom mee: \(mee?.minutes ?? -1) ≈ \(Int(meeMin))")
    check(tegen != nil && abs(Double(tegen!.minutes) - tegenMin) <= 1.5,
          "stroom tegen: \(tegen?.minutes ?? -1) ≈ \(Int(tegenMin))")
    check(mee?.legs.allSatisfy { ($0.along ?? 0) > 0.49 } == true, "stroom langs de vaarrichting positief")

    // Brug: waterstand 0,97 m NAP -> doorvaarthoogte 4,2 + (1,97 - 0,97) = 5,2 m
    check(mee?.bridgeClearance.map { abs($0 - 5.2) < 0.01 } == true, "doorvaarthoogte 5,2 m")
    check(mee?.bridgeTime == start, "naar de Kil: brug bij vertrek")
    check(tegen?.bridgeTime == tegen?.arrive, "naar Dordrecht: brug bij aankomst")

    // Te sterke stroom tegen: tocht kan nog, maar is rood met een waarschuwing
    let sterk = flatInput(3.0, from: start)
    let trips = Vaarplanner.trips(sterk, st, .toDordrecht, from: start)
    check(!trips.isEmpty, "tochten bij sterke stroom")
    if let first = trips.first {
        check(first.legs.contains { $0.tooStrong }, "te sterke stroom gemarkeerd")
        check(first.rating == .poor, "te sterke stroom = rood")
        check(first.warnings.contains { $0.contains("sterker") }, "waarschuwing stroom")
    }

    // Zonder stroomgegevens of buiten de verwachting: geen tocht
    var leeg = flatInput(0, from: start)
    leeg.current["DORD"] = Vaarplanner.Series()
    check(Vaarplanner.trip(leeg, st, .toKil, depart: start) == nil, "geen gegevens: geen tocht")
    check(Vaarplanner.trip(still, st, .toKil, depart: start + 70 * 3600) == nil, "na de verwachting: geen tocht")

    // Lage brug: boot hoger dan de doorvaarthoogte buiten de bedieningstijden = rood
    var hoog = st
    hoog.boatHeight = 6
    let nacht = iso("2026-06-15T23:00:00Z")  // 01:00 plaatselijk
    let nachtTrips = Vaarplanner.trips(flatInput(0, from: nacht), hoog, .toKil, from: nacht)
    if let t0 = nachtTrips.first {
        check(!t0.bridgeOpen && t0.rating == .poor, "brug dicht en te laag = rood")
        check(t0.warnings.contains { $0.contains("Prins Hendrikbrug") }, "waarschuwing brug")
        check(t0.dark, "01:00 is donker")
    } else {
        check(false, "tochten 's nachts")
    }
}

func testVaarplannerBest() {
    // Getijstroom als sinus (0,8 m/s, 12u25): de snelste tocht naar de Kil vaart met de eb mee.
    let start = iso("2026-06-15T04:00:00Z")
    var inp = flatInput(0, from: start)
    var s = Vaarplanner.Series()
    var t = start - 3600
    while t <= start + 60 * 3600 {
        s.t.append(t)
        s.v.append(0.8 * sin(2 * Double.pi * Double(t - start) / 44700))
        t += 600
    }
    for code in Vaarplanner.stationCodes { inp.current[code] = s }
    let st = Vaarplanner.Settings()
    let trips = Vaarplanner.trips(inp, st, .toKil, from: start)
    check(trips.count > 200, "tochten over 48 uur: \(trips.count)")
    check(zip(trips, trips.dropFirst()).allSatisfy { $1.depart - $0.depart == 600 }, "elke 10 minuten een vertrek")
    let fastest = trips.map(\.minutes).min() ?? 0, slowest = trips.map(\.minutes).max() ?? 0
    check(fastest < 84 && slowest > 84, "getij maakt verschil: \(fastest)-\(slowest) min")
    check(trips.filter { $0.minutes == fastest }.allSatisfy { $0.rating == .good }, "snelste is groen")
    check(trips.filter { $0.minutes - fastest > 45 }.allSatisfy { $0.rating == .poor }, "veel langer = rood")

    guard let best = Vaarplanner.best(trips, from: start, to: start + 24 * 3600) else {
        check(false, "beste tocht")
        return
    }
    check(best.rating == .good, "beste tocht is groen")
    check(best.minutes <= fastest + 2, "beste tocht hoort bij de snelste: \(best.minutes) vs \(fastest)")
    // Stroom mee in het midden van de tocht
    let mid = (best.depart + best.arrive) / 2
    check((s.value(at: mid) ?? 0) > 0.5, "beste tocht vaart met de eb mee")
    let run = Vaarplanner.plateau(trips, around: best)
    check(run.contains { $0.depart == best.depart }, "plateau bevat de beste tocht")
    check(run.first!.depart < best.depart || run.count == 1, "beste tocht in het midden van het plateau")
    check(zip(run, run.dropFirst()).allSatisfy { $1.depart - $0.depart == 600 }, "plateau is aaneengesloten")

    // Aankomen om: laatste vertrek dat op tijd aankomt
    let target = start + 10 * 3600
    if let late = Vaarplanner.latestDeparture(trips, arriveBy: target) {
        check(late.arrive <= target, "op tijd")
        if let next = trips.first(where: { $0.depart == late.depart + 600 }) {
            check(next.arrive > target, "10 minuten later is te laat")
        }
    } else {
        check(false, "laatste vertrek")
    }
    check(Vaarplanner.latestDeparture(trips, arriveBy: start) == nil, "te vroeg: geen tocht")

    // Alleen daglicht
    if let day = Vaarplanner.best(trips, from: start, to: start + 24 * 3600, daylightOnly: true) {
        check(!day.dark, "daglicht-tocht is niet donker")
    }
    check(Vaarplanner.best([], from: start, to: start + 3600) == nil, "geen tochten: geen beste")
}

// MARK: - Draaien

testTime()
testGrid()
testStations()
testFormat()
testRealTides()
testLevels()
testSineTides()
testParsing()
testAstro()
testVaarplannerHelpers()
testVaarplannerTrip()
testVaarplannerBest()

print(failures == 0 ? "Alle \(checks) iOS-tests geslaagd" : "\(failures) van \(checks) iOS-test(s) mislukt")
exit(failures == 0 ? 0 : 1)
