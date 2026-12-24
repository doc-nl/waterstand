// Tests op de Mac (zonder simulator of Xcode-project) voor de logica van de iOS-app: dezelfde
// gevallen als android/test/HostTest.java en LogicTest.java en test/host van de firmware, met echte
// antwoorden van Rijkswaterstaat.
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

/// Hoek van Holland, 26-11-2026: na een agger eerst een rimpel (-69), dan pas het echte laagwater (-73).
func testRimpelVoorLaagwater() {
    let p = [(-38, 116), (-7, -79), (0, -61), (6, -69), (8, -69), (9, -68), (11, -68), (15, -73), (20, -59), (35, 129), (73, -82), (100, 140)]
    let d = WaterData(now: NOW)
    for (a, b) in zip(p, p.dropFirst()) {
        for i in a.0...b.0 {
            let f = Double(i - a.0) / Double(b.0 - a.0)
            d.put(WaterData.verwachting, NOW + i * 600, Double(a.1) + f * Double(b.1 - a.1))
        }
    }
    d.valid = true
    let ti = d.nextTides(NOW)
    check(ti.lw.valid && ti.lw.value == -73 && ti.lw.time == NOW + 15 * 600, "rimpel voor laagwater: \(ti.lw.value)")
    check(ti.agger && ti.lw2.value == -79, "agger blijft: \(ti.lw2.value)")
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

// MARK: - Draaien

testTime()
testGrid()
testStations()
testFormat()
testRealTides()
testLevels()
testSineTides()
testRimpelVoorLaagwater()
testParsing()
testAstro()

print(failures == 0 ? "Alle \(checks) iOS-tests geslaagd" : "\(failures) van \(checks) iOS-test(s) mislukt")
exit(failures == 0 ? 0 : 1)
