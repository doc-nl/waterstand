import SwiftUI
import UIKit

/// Hoofdscherm: waterstand van het dichtstbijzijnde (of gekozen) meetpunt van Rijkswaterstaat,
/// met grafiek, hoog- en laagwater, opzet en maan. Opmaak zoals op het ronde ESP32-scherm.
struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showInfo = false
    @State private var showKalender = false
    /// Springtij/doodtij vandaag volgens de getijkalender (nil = geen getij van het meetpunt: dan de maan).
    @State private var snToday: (key: String, sn: Int?)?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Theme.bg.ignoresSafeArea()
                if verticalSizeClass == .compact {
                    // Liggend: gegevens links, grafiek rechts
                    HStack(spacing: 0) {
                        // Bij grotere tekst krijgt de linkerkolom wat meer ruimte, anders werd het getal "+…"
                        let col = geo.size.width * (typeSize > .large ? 0.48 : 0.42)
                        info(height: geo.size.height, width: col)
                            .frame(width: col)
                        ChartView()
                            .padding(.top, 12)
                            .padding(.bottom, 8)
                            .padding(.trailing, 8)
                    }
                } else {
                    VStack(spacing: 0) {
                        VStack(spacing: 0) {
                            header
                            bigRow(numberSize: max(48, min(86, geo.size.height * 0.13)))
                        }
                        .contentShape(Rectangle())
                        .simultaneousGesture(stationSwipe)
                        legend
                        ChartView()
                            .padding(.top, 4)
                            .frame(maxHeight: .infinity)
                        tides
                        extras
                        buttons
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                    .padding(.bottom, 4)
                    // Nooit breder dan het scherm (smal toestel of weergave Grotere tekst)
                    .frame(width: geo.size.width)
                }
            }
            .volgTekstgrootte()
            .nightFilter(model.nightActive)
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsView().environmentObject(model).nightFilter(model.nightActive)
        }
        .sheet(isPresented: $model.showPicker) {
            NavigationStack { StationPickerView() }
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .nightFilter(model.nightActive)
        }
        .fullScreenCover(isPresented: $model.showMoon) {
            MoonScreen().environmentObject(model).nightFilter(model.nightActive)
        }
        .sheet(isPresented: $model.showExtra) {
            ExtraView().environmentObject(model).nightFilter(model.nightActive)
        }
        .sheet(isPresented: $showInfo) { InfoView().nightFilter(model.nightActive) }
        .fullScreenCover(isPresented: $showKalender) {
            GetijKalenderView(station: model.kalenderStation, gekozen: model.station, now: model.now)
                .environmentObject(model)
                .nightFilter(model.nightActive)
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { model.resume() } else if scenePhase == .background { model.pause() }
        }
        .onAppear { model.resume() }
        // Een fout (geen verbinding, geen data) ook uitspreken: hij verschijnt zonder focuswissel
        .onChange(of: model.statusKind == .error ? model.statusText : "") { _, tekst in
            if !tekst.isEmpty { Voorlezen.meld(tekst) }
        }
        .task(id: snKey) { await loadSpringNeap() }
    }

    private func info(height: CGFloat, width: CGFloat) -> some View {
        // Het grote getal mag niet breder worden dan wat naast maan en eenheid overblijft
        // (ongeveer 2,6 keer de lettergrootte voor "+123"), anders kapt SwiftUI het af tot "+…".
        let room = width - 24 - Schaal.size(76, max: 1.15) - Schaal.size(84, max: Schaal.hoofdMax) - 16
        let gegevens = VStack(spacing: 0) {
            VStack(spacing: 0) {
                header
                bigRow(numberSize: max(36, min(86, height * 0.2, room / 2.6)))
            }
            .contentShape(Rectangle())
            .simultaneousGesture(stationSwipe)
            legend
            tides
            extras
        }
        // Past het niet (lage iPhone, grotere tekst), dan schuiven de gegevens en blijven de knoppen staan
        return ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                gegevens
                buttons
                Spacer(minLength: 0)
            }
            VStack(spacing: 0) {
                ScrollView { gegevens }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicatorsFlash(onAppear: true)
                buttons
            }
        }
        .padding(.horizontal, 12)
    }

    /// Veeg over naam of getal: naar links het volgende (verder weg), naar rechts het vorige meetpunt.
    private var stationSwipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { v in
                let dx = v.translation.width, dy = v.translation.height
                if abs(dx) >= 80 && abs(dy) * 2 < abs(dx) { model.stationStep(dx < 0 ? 1 : -1) }
            }
    }

    // MARK: - Meetpunt en status

    private var header: some View {
        VStack(spacing: 0) {
            StationName(text: model.station?.naam ?? L("Meetpunt kiezen")) { model.showPicker = true }
                .accessibilityActions { stationActions }
                .padding(.top, 8)
                .padding(.bottom, 4)
            let status = model.status
            Text(status.0.isEmpty ? " " : status.0)
                .font(.hoofd(14))
                .foregroundColor(status.1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)
                .contentShape(Rectangle())
                .onTapGesture { model.showPicker = true }
        }
    }

    // MARK: - Maan, groot getal, eenheid en trend

    private func bigRow(numberSize: CGFloat) -> some View {
        let v = valueInfo
        return HStack(alignment: .center, spacing: 0) {
            Button {
                model.showMoon = true
            } label: {
                VStack(spacing: 4) {
                    MoonView(phase: WaterData.moonPhase(model.now))
                        .frame(width: 34, height: 34)
                    ForEach(moonText, id: \.self) { line in
                        // Past "wassend 23%" niet (smal scherm, weergave Grotere tekst), dan op
                        // twee regels in plaats van "wassend 2…"
                        ViewThatFits(in: .horizontal) {
                            Text(line).lineLimit(1).fixedSize()
                            Text(line)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .minimumScaleFactor(0.7)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.hoofd(13))
                        .foregroundColor(Theme.dim)
                    }
                }
                .padding(.vertical, 8)
                // Breder bij grotere Tekstgrootte, anders valt "wassend 23%" af
                .frame(width: Schaal.size(76, max: 1.15))
            }
            .buttonStyle(.plain)
            // Met de zichtbare tekst erin, zodat Stembediening hem ook daarop vindt
            .accessibilityLabel(L("Zon en maan, {0}", moonText.joined(separator: ", ")))
            .accessibilityInputLabels([L("Zon en maan"), L("Maan")] + moonText)

            Text(v.number)
                .font(.system(size: numberSize, weight: .black))
                .tracking(-0.03 * numberSize)
                .foregroundColor(v.numberColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                // Vaste hoogte: een breed getal (zoals -238 bij Antwerpen) wordt kleiner
                // geschaald, en dan zou de regel lager worden en de grafiek op en neer springen
                .frame(height: UIFont.systemFont(ofSize: numberSize, weight: .black).lineHeight)
                .layoutPriority(1)
                .padding(.leading, 4)
                .padding(.trailing, 12)
                // VoiceOver: getal, eenheid en trend als één zin; vegen omhoog/omlaag = ander meetpunt
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(bigSentence(v))
                .accessibilityActions { stationActions }

            VStack(alignment: .leading, spacing: 4) {
                Text(model.unitShown)
                    .font(.hoofd(17, weight: .medium))
                    .foregroundColor(Theme.stn)
                Text(v.trend)
                    .font(.hoofd(17, weight: .medium))
                    .foregroundColor(v.trendColor)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: Schaal.size(84, max: Schaal.hoofdMax), alignment: .leading)
            .accessibilityHidden(true)
        }
        // Ook met een trendtekst van drie regels ("verwacht" + dag + tijd) blijft de regel even hoog
        .frame(maxWidth: .infinity, minHeight: 4 + 4 * UIFont.systemFont(ofSize: Schaal.size(17, max: Schaal.hoofdMax), weight: .medium).lineHeight)
    }

    /// Het grote getal voor VoiceOver: "Waterstand +85 cm NAP, stijgt 6 cm per uur", of bij de
    /// cursor "+90 cm NAP, verwacht za 14:20".
    private func bigSentence(_ v: ValueInfo) -> String {
        if model.cursorSlot < 0 { return model.hoofdZin }
        if v.raw == WaterData.noValue { return v.trend }
        return "\(v.number) \(model.unitShown), \(v.trend)"
    }

    /// Acties voor VoiceOver in plaats van vegen over naam of getal.
    @ViewBuilder
    private var stationActions: some View {
        Button(L("Volgend meetpunt")) { model.meetpuntVoorlezen(1) }
        Button(L("Vorig meetpunt")) { model.meetpuntVoorlezen(-1) }
    }

    /// Onder het maantje: "nieuwe maan", "volle maan" of "wassend 34%" / "afnemend 34%",
    /// met springtij of doodtij eronder. Alleen een percentage ("0%") zei bij nieuwe maan weinig.
    private var moonText: [String] {
        let p = WaterData.moonPhase(model.now)
        let sn = springNeapToday
        let name = Astro.phaseName(p)
        let pct = Int((WaterData.moonIllumination(p) * 100).rounded())
        var lines = [name == L("Nieuwe maan") || name == L("Volle maan") ? name.lowercased()
                     : (p < 0.5 ? L("wassend {0}%", pct) : L("afnemend {0}%", pct))]
        if sn != 0 { lines.append(sn > 0 ? L("springtij") : L("doodtij")) }
        return lines
    }

    /// Sleutel voor springtij/doodtij vandaag: meetpunt van de getijkalender en de datum.
    private var snKey: String? {
        guard let st = model.kalenderStation else { return nil }
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: TimeInterval(model.now)))
        return "\(st.code)|\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    /// Springtij (+1), doodtij (−1) of geen van beide (0) vandaag: met getij van het meetpunt alleen
    /// op de springtij- of doodtijdag uit de getijkalender (zoals op het maanscherm), anders volgens de maan.
    private var springNeapToday: Int {
        guard let key = snKey else { return WaterData.springNeap(model.now) }
        guard let v = snToday, v.key == key else { return 0 }  // nog aan het ophalen: niets tonen
        return v.sn ?? WaterData.springNeap(model.now)
    }

    /// Haalt de maand van de getijkalender (klein, daarna op schijf) en kijkt of vandaag springtij of doodtij is.
    private func loadSpringNeap() async {
        guard let key = snKey, let st = model.kalenderStation else { return }
        let now = model.now
        let c = Calendar.current.dateComponents([.year, .month], from: Date(timeIntervalSince1970: TimeInterval(now)))
        var sn: Int?
        if let mo = try? await GetijKalender.month(code: st.code, msl: st.has(Stations.M), year: c.year ?? 2026, month: c.month ?? 1),
           mo.tidal, let d = mo.days.first(where: { now >= $0.start && now < $0.end }) {
            sn = d.spring ? 1 : d.neap ? -1 : 0
        }
        snToday = (key, sn)
    }

    private struct ValueInfo {
        var number = Format.minus
        var numberColor = Theme.text
        var trend = ""
        var trendColor = Theme.up
        /// Waarde achter het grote getal in cm NAP (voor de waterdiepte).
        var raw = WaterData.noValue
    }

    /// Groot getal en trend. Zonder schuiven: de laatste meting met trend. Is de grafiek
    /// verschoven of gezoomd, dan de stand op het tijdstip van de cursor met dat tijdstip, in
    /// de kleur van die lijn. In het verleden altijd de gemeten waarde (niet wat er destijds
    /// verwacht werd); de verwachting alleen waar (nog) geen meting is, anders astronomisch.
    private var valueInfo: ValueInfo {
        let d = model.shown
        var r = ValueInfo()
        let cursor = model.cursorSlot
        if cursor >= 0 {
            var src = WaterData.meting
            var v = d.measuredAt(cursor)
            if v == WaterData.noValue { src = WaterData.verwachting; v = d.valueAt(src, cursor) }
            if v == WaterData.noValue { src = WaterData.astronomisch; v = d.valueAt(src, cursor) }
            let t = model.cursorLabel(cursor)
            if v == WaterData.noValue {
                r.trend = L("geen data {0}", t)
                r.trendColor = Theme.dim
            } else {
                r.number = Format.signed(model.display(v))
                r.raw = v
                let what = src == WaterData.meting ? L("gemeten") : src == WaterData.verwachting ? L("verwacht") : L("astro")
                let col = src == WaterData.meting ? Theme.meas : src == WaterData.verwachting ? Theme.fcst : Theme.leg
                r.trend = "\(what) \(t)"
                r.trendColor = col
                r.numberColor = col  // in de kleur van de lijn: blauw gemeten, rood verwacht, grijs astro
            }
        } else if d.valid && d.lastSlot >= 0 {
            r.number = Format.signed(model.display(d.lastMeasurement))
            r.raw = d.lastMeasurement
            let rate = d.ratePerHour()
            if rate != WaterData.noValue {
                let arrow = rate > 0 ? "\u{2191}" : rate < 0 ? "\u{2193}" : "\u{2192}"
                r.trend = "\(arrow) " + L("{0} cm/u", abs(rate))
                r.trendColor = rate > 0 ? Theme.up : rate < 0 ? Theme.down : Theme.stn
            }
        }
        return r
    }

    // MARK: - Legenda

    private var legend: some View {
        let d = model.shown
        let cursor = model.cursorSlot
        let last = d.lastSlot
        // Alle getallen in de legenda horen bij hetzelfde moment als het grote getal
        let at = cursor >= 0 ? cursor : last >= 0 ? last : WaterData.nowSlot
        // Cursor in het gemeten verleden: daar telt de meting, niet wat er destijds verwacht
        // werd, dus geen "Verwacht" in de legenda (wel astro en opzet)
        let pastCursor = cursor >= 0 && d.isMeasuredPast(cursor) && d.measuredAt(cursor) != WaterData.noValue
        let f = d.valueAt(WaterData.verwachting, at)
        let a = d.valueAt(WaterData.astronomisch, at)
        // Reeksen die Rijkswaterstaat voor dit meetpunt niet levert, niet in de legenda
        // Cursor in de toekomst: het grote getal is dan al de verwachting, dus niet nog eens
        // "Verwacht" met dezelfde waarde in de legenda
        let numberIsForecast = cursor >= 0 && !pastCursor && d.measuredAt(cursor) == WaterData.noValue
            && f != WaterData.noValue
        let hasF = d.hasSeries(WaterData.verwachting) && !pastCursor && !numberIsForecast
        let hasA = d.hasSeries(WaterData.astronomisch)
        let mSlot = cursor >= 0 ? cursor : last
        let m = cursor >= 0 ? d.measuredAt(cursor) : last >= 0 ? d.lastMeasurement : WaterData.noValue
        let aM = d.valueAt(WaterData.astronomisch, mSlot)
        return VStack(spacing: 0) {
            // De regel houdt altijd zijn hoogte, ook als er niets in staat (bijv. Antwerpen:
            // geen astronomisch getij), anders springt de grafiek op en neer bij het schuiven
            ZStack {
                legendText(L("Astro") + " 0", Theme.leg).hidden()
                let fText: String? = hasF ? L("Verwacht") + " " + (f != WaterData.noValue ? Format.signed(model.display(f)) : "?") : nil
                let aText: String? = hasA ? L("Astro") + " " + (a != WaterData.noValue ? Format.signed(model.display(a)) : "?") : nil
                let oText: String? = m != WaterData.noValue && aM != WaterData.noValue ? L("opzet") + " " + Format.signed(m - aM) : nil
                // Op één regel als het past; anders (liggend, grotere tekst) opzet op een tweede regel
                // in plaats van "Verwac…"; pas als ook dat niet past kleiner.
                ViewThatFits(in: .horizontal) {
                    legendRow(fText, aText, oText).fixedSize()
                    VStack(spacing: 2) {
                        legendRow(fText, aText, nil).fixedSize()
                        if oText != nil { legendRow(nil, nil, oText).fixedSize() }
                    }
                    VStack(spacing: 2) {
                        if fText != nil { legendRow(fText, nil, nil).fixedSize() }
                        if aText != nil { legendRow(nil, aText, nil).fixedSize() }
                        if oText != nil { legendRow(nil, nil, oText).fixedSize() }
                    }
                    legendRow(fText, aText, oText)
                }
            }
            .padding(.vertical, 6)
            .opacity(d.valid ? 1 : 0)
            // Echte waterdiepte (ALAT aan en kaartdiepte ingevuld) op een eigen regel: in de
            // legenda zelf werd "Verwacht" dan afgekapt
            if d.valid, let depth = model.depthText(valueInfo.raw) {
                Text(depth)
                    .font(.hoofd(15, weight: .semibold))
                    .foregroundColor(Theme.meas)
                    .padding(.bottom, 4)
            }
            if let note {
                Text(note)
                    .font(.hoofd(13))
                    .foregroundColor(Theme.dim)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var note: String? {
        let d = model.shown
        guard d.valid, let station = model.station else { return nil }
        let hasF = d.hasSeries(WaterData.verwachting), hasA = d.hasSeries(WaterData.astronomisch)
        let hasM = d.hasSeries(WaterData.meting)
        if let from = d.astroFrom {
            let km = Format.km(Stations.distanceKm(station.lat, station.lon, from))
            return L("astronomisch getij van {0} ({1} km)", from.naam, km)
        }
        if !hasM || (!hasF && station.has(Stations.V)) || (!hasA && station.has(Stations.T)) {
            var parts: [String] = []
            if !hasM { parts.append(L("geen metingen")) }
            if !hasF { parts.append(L("geen verwachting")) }
            if !hasA { parts.append(L("geen astronomisch getij")) }
            return L("{0} van {1} voor dit meetpunt", parts.joined(separator: ", "), station.land.bron)
        }
        return nil
    }

    /// Verwacht, Astro en opzet (wat er is) naast elkaar, met hun streepje.
    private func legendRow(_ f: String?, _ a: String?, _ o: String?) -> some View {
        HStack(spacing: 0) {
            if let f {
                Swatch(color: Theme.fcst, lijn: .dun)
                legendText(f, Theme.leg)
            }
            if let a {
                Swatch(color: Theme.astro, lijn: .stippels)
                legendText(a, Theme.leg)
            }
            if let o { legendText(o, Theme.stn) }
        }
    }

    private func legendText(_ s: String, _ color: Color) -> some View {
        Text(s)
            .font(.hoofd(15, weight: .medium))
            .foregroundColor(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.leading, 6)
            .padding(.trailing, 12)
    }

    // MARK: - Hoog- en laagwater

    private var tides: some View {
        let d = model.shown
        let ti = d.valid ? d.shownTides(max(d.fetchedAt, model.now)) : WaterData.TideInfo()
        var line = Text("")
        if ti.hw.valid { line = line + tide(L("HW"), ti.hw) }
        if ti.hw.valid && ti.lw.valid { line = line + Text("   \(Format.dot)   ") }
        if ti.lw.valid { line = line + tide(L("LW"), ti.lw) }
        line = line.font(.hoofd(17, weight: .medium)).foregroundColor(Theme.leg)
        // Waar HW en LW vandaan komen, in de kleur van die lijn in de grafiek
        let bron = Text(ti.verwacht ? L("verwacht") : L("astronomisch"))
            .font(.hoofd(14, weight: .medium))
            .foregroundColor(ti.verwacht ? Theme.fcst : Theme.astro)
        return VStack(spacing: 2) {
            if ti.hw.valid || ti.lw.valid {
                // Op één regel als het past, anders het woord erboven
                ViewThatFits(in: .horizontal) {
                    (bron + Text("   ") + line).lineLimit(1).fixedSize()
                    VStack(spacing: 0) {
                        bron.lineLimit(1)
                        line.lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.getijZin)
            }
            if ti.agger && ti.lw2.valid {
                let t = "\(Format.tideClock(ti.lw2.time, now: model.now)) \(Format.signed(model.display(ti.lw2.value)))"
                Text(ti.lw2.time > ti.lw.time ? L("agger · 2e laagwater {0}", t)
                     : L("agger · 1e laagwater was {0}", t))
                    .font(.hoofd(14))
                    .foregroundColor(Theme.dim)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private func tide(_ what: String, _ t: WaterData.Tide) -> Text {
        Text(what).foregroundColor(Theme.dim) + Text(" \(Format.tideClock(t.time, now: model.now)) \(Format.signed(model.display(t.value)))")
    }

    // MARK: - Watertemperatuur, wind en afvoer

    /// Eén regel: temperatuur van het dichtstbijzijnde meetpunt dat die meet, wind op het meetpunt, afvoer van Rijn en Maas
    /// met een pijl voor de verwachting over 24 uur. Tik voor details.
    @ViewBuilder
    private var extras: some View {
        let parts = model.extra.map { extrasParts($0) } ?? []
        if model.extraOn, !parts.isEmpty {
            Button { model.showExtra = true } label: {
                // Past het niet op één regel (smal scherm, weergave Grotere tekst), dan verder op een
                // tweede regel in plaats van afkappen; pas als ook dat niet past kleiner.
                ViewThatFits(in: .horizontal) {
                    extrasJoin(parts).lineLimit(1).fixedSize()
                    VStack(spacing: 2) {
                        let k = (parts.count + 1) / 2
                        extrasJoin(Array(parts[..<k])).lineLimit(1).fixedSize()
                        extrasJoin(Array(parts[k...])).lineLimit(1).fixedSize()
                    }
                    // Elk onderdeel op een eigen regel, allemaal even groot (liggend met grotere tekst
                    // werd de temperatuur anders veel kleiner dan wind en afvoer)
                    VStack(spacing: 2) {
                        ForEach(parts.indices, id: \.self) { i in
                            parts[i].lineLimit(1).fixedSize()
                        }
                    }
                    VStack(spacing: 2) {
                        ForEach(parts.indices, id: \.self) { i in
                            parts[i].lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                }
                .font(.hoofd(15, weight: .medium))
                .foregroundColor(Theme.leg)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("Details over wind, watertemperatuur en afvoer"))
            .accessibilityInputLabels([model.windOn ? L("Wind en water") : L("Temperatuur en afvoer"),
                                       L("Watertemperatuur"), L("Rivierafvoer"), L("Wind")])
        } else if model.windOn || ((model.tempOn || model.flowOn) && (model.station?.land ?? .nl) == .nl) {
            // Ruimte vasthouden tot de gegevens er zijn, zodat de grafiek niet verspringt
            Text(" ")
                .font(.hoofd(15, weight: .medium))
                .padding(.vertical, 4)
                .accessibilityHidden(true)
        }
    }

    private func extrasParts(_ e: Extra.Info) -> [Text] {
        var parts: [Text] = []
        if model.tempOn, let t = e.temp {
            // VoiceOver: "Watertemperatuur 7,2 °C" in plaats van de naam van het symbool
            parts.append((Text(Image(systemName: "thermometer.medium")).foregroundColor(Theme.dim)
                          + Text(" " + Extra.celsius(t.value)))
                .accessibilityLabel(L("Watertemperatuur") + " " + Extra.celsius(t.value)))
        }
        if model.windOn, let w = e.wind {
            // Pijl waar de wind heen waait, zoals op een weerkaart; voorgelezen als hele zin
            parts.append((Text(Image(systemName: "wind")).foregroundColor(Theme.dim)
                          + Text(" " + Wind.short(w.now)))
                .accessibilityLabel(Wind.spoken(w.now)))
        }
        if model.flowOn {
            for f in e.flows {
                // VoiceOver: "Rijn 2.027 m³/s, neemt af" in plaats van de pijl
                let spoken = Extra.arrowSpoken(f.value, f.in24h)
                parts.append((Text(L(f.river.label) + " ").foregroundColor(Theme.dim)
                              + Text(Extra.flow(f.value)) + Text(" " + Extra.arrow(f.value, f.in24h)))
                    .accessibilityLabel(L(f.river.label) + " " + Extra.flow(f.value) + (spoken.isEmpty ? "" : ", " + spoken)))
            }
        }
        return parts
    }

    private func extrasJoin(_ parts: [Text]) -> Text {
        guard let first = parts.first else { return Text("") }
        return parts.dropFirst().reduce(first) { $0 + Text("   \(Format.dot)   ").foregroundColor(Theme.dim) + $1 }
    }

    // MARK: - Knoppen

    private var buttons: some View {
        HStack(spacing: 0) {
            Button {
                if !model.fetching { model.fetch() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.hoofd(22, weight: .semibold))
                    .frame(minWidth: 40, idealWidth: 68, maxWidth: 68, minHeight: 44)
            }
            .accessibilityLabel(L("Verversen"))
            Button {
                showKalender = true
            } label: {
                Image(systemName: "calendar")
                    .font(.hoofd(22, weight: .semibold))
                    .frame(minWidth: 40, idealWidth: 68, maxWidth: 68, minHeight: 44)
            }
            .accessibilityLabel(L("Getijkalender"))
            .accessibilityInputLabels([L("Getijkalender"), L("Kalender")])
            Button {
                showInfo = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.hoofd(22, weight: .semibold))
                    .frame(minWidth: 40, idealWidth: 68, maxWidth: 68, minHeight: 44)
            }
            .accessibilityLabel(L("Informatie: handleiding en uitleg over het getij"))
            .accessibilityInputLabels([L("Informatie"), L("Informatie: handleiding en uitleg over het getij")])
            Button {
                model.showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.hoofd(22))
                    .frame(minWidth: 40, idealWidth: 68, maxWidth: 68, minHeight: 44)
            }
            .accessibilityLabel(L("Instellingen"))
        }
        .foregroundColor(Theme.gear)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }
}

/// Kleurstreepje in de legenda, met hetzelfde patroon als de lijn in de grafiek.
struct Swatch: View {
    let color: Color
    var lijn = Lijn.vol

    var body: some View {
        HStack(spacing: 3) {
            switch lijn {
            case .vol:
                color.frame(width: 18)
            case .dun:
                color.frame(width: 22, height: 2)
            case .stippels:
                ForEach(0..<3, id: \.self) { _ in color.frame(width: 4) }
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

/// Naam van het meetpunt. Is die afgekapt, dan schuift hij bij een tik één keer door om de rest
/// te tonen; anders (en bij lang drukken) meetpunt kiezen. Met Verminder beweging schuift er niets:
/// een lange naam staat dan op twee regels. VoiceOver en Stembediening openen altijd de keuzelijst.
struct StationName: View {
    let text: String
    let onPick: () -> Void

    @State private var offset: CGFloat = 0
    @State private var scrolling = false
    @State private var boxWidth: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Bij een grotere Tekstgrootte of Verminder beweging mag de naam over twee regels (dan niet doorschuiven).
    private var twoLines: Bool { typeSize > .large || reduceMotion }

    private static var font: UIFont { UIFont.systemFont(ofSize: Schaal.size(20, max: Schaal.hoofdMax), weight: .medium) }

    init(text: String, onPick: @escaping () -> Void) {
        self.text = text
        self.onPick = onPick
    }

    var body: some View {
        ZStack {
            if scrolling {
                Text(text)
                    .fixedSize()
                    .offset(x: offset)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(text)
                    .lineLimit(twoLines ? 2 : 1)
                    .multilineTextAlignment(.center)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity)
            }
        }
        .font(.hoofd(20, weight: .medium))
        .foregroundColor(Theme.stn)
        .clipped()
        .background(GeometryReader { g in
            Color.clear
                .onAppear { boxWidth = g.size.width }
                .onChange(of: g.size.width) { boxWidth = g.size.width }
        })
        .contentShape(Rectangle())
        .onTapGesture { if !scrollOnce() { onPick() } }
        .onLongPressGesture { onPick() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(L("Meetpunt kiezen"))
        .accessibilityInputLabels([text, L("Meetpunt kiezen")])
        .accessibilityAction { onPick() }
    }

    /// Laat de naam één keer doorschuiven; false als de naam al past.
    private func scrollOnce() -> Bool {
        if scrolling { return true }
        if twoLines { return false }
        let full = (text as NSString).size(withAttributes: [.font: StationName.font]).width
        let over = ceil(full - boxWidth)
        guard boxWidth > 0, over > 0 else { return false }
        // heen met ongeveer 60 punten per seconde, 1,5 s stil, dan terug naar het begin
        let move = max(1.2, Double(over) / 60)
        offset = 0
        scrolling = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            withAnimation(.linear(duration: move)) { offset = -over }
            try? await Task.sleep(nanoseconds: UInt64((move + 1.5) * 1e9))
            withAnimation(.linear(duration: move)) { offset = 0 }
            try? await Task.sleep(nanoseconds: UInt64(move * 1e9))
            scrolling = false
        }
        return true
    }
}

/// Nachtmodus: alles in rood en gedimd, zoals de nachtstand van de ESP32-schermen.
struct NightFilter: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        // Altijd dezelfde modifiers (alleen andere waarden), zodat de toestand van de views blijft
        content
            .grayscale(on ? 1 : 0)
            .colorMultiply(on ? Color(red: 0.8, green: 0.1, blue: 0.06) : .white)
    }
}

extension View {
    func nightFilter(_ on: Bool) -> some View { modifier(NightFilter(on: on)) }
}
