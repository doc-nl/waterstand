import CoreLocation
import SwiftUI
import UIKit
import WidgetKit

/// Toestand van de app: meetpunt, locatie, gegevens, instellingen en het zichtbare venster
/// van de grafiek. Zelfde logica als MainActivity.java van de Android-app.
@MainActor
final class AppModel: NSObject, ObservableObject {
    static let maker = "Marc Elvery"
    static let repoURL = URL(string: "https://github.com/doc-nl/waterstand")!
    /// Uitleg van Rijkswaterstaat over waterdata (Centraal Toegangspunt Data).
    static let rwsDataURL = URL(string: "https://rijkswaterstaatdata.nl/onze-data/waterdata/")!
    /// Wind bij het meetpunt; Open-Meteo vraagt een vermelding met link (CC BY 4.0).
    static let openMeteoURL = URL(string: "https://open-meteo.com/")!
    /// Privacyverklaring, in de taal van de app.
    static var privacyURL: URL {
        URL(string: "https://doc-nl.github.io/waterstand/privacy.html" + (Taal.huidig == .en ? "#en" : ""))!
    }

    private static let refreshS = 5 * 60  // Rijkswaterstaat meet elke 10 minuten
    private static let retryS = 60
    static let maxHours = 48
    static let defaultHours = 12
    /// Standen voor "Uren terug/vooruit": per uur tot 12, daarna grotere stappen.
    static let hourSteps = Array(1...12) + [18, 24, 36, 48]
    /// Uitzoomen tot het hele opgehaalde bereik: 48 uur terug tot 48 uur vooruit.
    static let minSpanH = 1.0, maxSpanH = Double(WaterData.maxHours + WaterData.fetchHoursAhead)

    enum Kind { case info, warning, error }

    private let defaults = UserDefaults.standard
    private let location = CLLocationManager()

    @Published private(set) var shown = WaterData(now: AppModel.nowS())
    @Published private(set) var dataVersion = 0
    @Published private(set) var station: Stations.Station?
    private var autoReplaced: Stations.Station?  // dichtstbijzijnde meetpunt dat geen metingen gaf
    /// Meetpunt waar `shown` bij hoort (ook als het uit de cache komt), of nil.
    private var shownFor: Stations.Station?
    @Published private(set) var homeLat = Double.nan
    @Published private(set) var homeLon = Double.nan
    @Published private(set) var hoursBack = 12
    @Published private(set) var hoursAhead = 12
    /// Alarm: -1 = grenzen van Rijkswaterstaat, 0 = uit, anders een eigen niveau (cm NAP).
    @Published private(set) var warnMode = -1
    /// Laatst gekozen eigen niveau (blijft bewaard als je even naar RWS of Uit gaat).
    @Published private(set) var customLevel = 200
    /// Nachtmodus: 0 = uit, 1 = aan, 2 = automatisch (volgt het donkere thema van de telefoon).
    @Published private(set) var nightMode = 0
    @Published private(set) var systemDark = false
    @Published private(set) var statusText = ""
    @Published private(set) var statusKind = Kind.info
    @Published private(set) var toast: String?
    private var toastUntil = 0.0
    @Published private(set) var fetching = false
    private var lastFetch = 0
    private var fetchGeneration = 0
    @Published private(set) var now = AppModel.nowS()

    /// Zichtbaar venster in uren t.o.v. nu (negatief = verleden).
    @Published private(set) var viewFrom = -12.0
    @Published private(set) var viewTo = 12.0
    /// Door de gebruiker geplaatste cursorlijn, in uren t.o.v. nu; nil = geen.
    @Published private(set) var cursorT: Double?

    /// Watertemperatuur en rivierafvoer (zie Extra.swift); nil = nog niet opgehaald.
    @Published private(set) var extra: Extra.Info?
    private var extraFor = ""
    private var extraFetching = false
    /// Wat er bij de laatste keer ophalen gevraagd is, zodat een net aangezette schakelaar meteen ophaalt.
    private var extraAskedRws = false
    private var extraAskedWind = false
    @Published var showExtra = false

    @Published var showSettings = false
    @Published var showPicker = false
    @Published var showMoon = false

    private var tickTask: Task<Void, Never>?

    nonisolated static func nowS() -> Int { Int(Date().timeIntervalSince1970) }

    override init() {
        Taal.pasToe()
        super.init()
        // Nieuwe sleutels (versie 1.2): de oude keuzes van de tik-zoomstanden vervallen.
        hoursBack = AppModel.clampHours(defaults.object(forKey: "back2") as? Int ?? AppModel.defaultHours)
        hoursAhead = AppModel.clampHours(defaults.object(forKey: "ahead2") as? Int ?? AppModel.defaultHours)
        warnMode = defaults.object(forKey: "warn") as? Int ?? AppModel.warnRws
        customLevel = defaults.object(forKey: "warnCustom") as? Int ?? (AppModel.isCustom(warnMode) ? warnMode : 200)
        nightMode = max(0, min(2, defaults.integer(forKey: "night")))
        systemDark = AppModel.readSystemDark()
        if let plek = Plek.laad(defaults) {
            homeLat = plek.lat
            homeLon = plek.lon
        }
        viewFrom = -Double(hoursBack)
        viewTo = Double(hoursAhead)
        location.delegate = self
        location.desiredAccuracy = kCLLocationAccuracyKilometer
        applyKeepScreenOn()
        Stations.refreshActive(defaults)
        chooseStation()
        loadGermanStations()
        switch location.authorizationStatus {
        case .notDetermined: location.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: updateLocation()
        default: break
        }
    }

    // MARK: - Levenscyclus

    /// App komt naar voren: elke 30 seconden status bijwerken en zo nodig verversen.
    func resume() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
        refreshSystemDark()
        if hasLocationPermission { updateLocation() }
        loadGermanStations()
    }

    func pause() {
        tickTask?.cancel()
        tickTask = nil
        Meldingen.planAchtergrond()
    }

    private func tick() {
        now = AppModel.nowS()
        refreshSystemDark()
        let wait = shown.valid && statusKind != .error ? AppModel.refreshS : AppModel.retryS
        if !fetching && station != nil && now - lastFetch >= wait { fetch() }
    }

    // MARK: - Instellingen

    var autoStation: Bool { (defaults.string(forKey: "station") ?? "").isEmpty }

    var showBare: Bool {
        get { defaults.bool(forKey: "bare") }
        set {
            objectWillChange.send()
            defaults.set(newValue, forKey: "bare")
            chooseStation()
        }
    }

    // MARK: - Taal

    /// Taal: 0 = automatisch (volgt het toestel), daarna de talen in de volgorde van `Taal.allCases`.
    var taalKeuze: Int {
        guard let t = Taal(rawValue: defaults.string(forKey: Taal.prefKey) ?? "") else { return 0 }
        return (Taal.allCases.firstIndex(of: t) ?? -1) + 1
    }

    func setTaal(_ keuze: Int) {
        let pref = keuze > 0 && keuze <= Taal.allCases.count ? Taal.allCases[keuze - 1].rawValue : "auto"
        defaults.set(pref, forKey: Taal.prefKey)
        Taal.pasToe(defaults)
        syncTaalWidgets()
        objectWillChange.send()
        // Meldingen die al klaarstonden opnieuw opbouwen in de nieuwe taal
        if station == nil { chooseStation() } else if statusKind == .info { statusText = "" }
        dataVersion += 1
    }

    /// Geeft de taal door aan de widgets en tekent ze opnieuw als er iets veranderd is. Ook bij het
    /// starten, voor wie al een taal gekozen had voordat de widgets die konden lezen.
    func syncTaalWidgets() {
        let pref = defaults.string(forKey: Taal.prefKey) ?? "auto"
        guard (Taal.inWidgets ?? "auto") != pref else { return }
        Taal.inWidgets = pref
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Landen

    func landOn(_ land: Stations.Land) -> Bool { Stations.enabled(land, defaults) }

    /// Land aan of uit. Minstens een land blijft aan. Van een land dat uit staat wordt niets
    /// opgehaald, ook niet als daar eerder een vast meetpunt gekozen was.
    func setLand(_ land: Stations.Land, _ on: Bool) {
        if !on && !Stations.Land.allCases.contains(where: { $0 != land && landOn($0) }) { return }
        objectWillChange.send()
        defaults.set(on, forKey: land.key)
        Stations.refreshActive(defaults)
        chooseStation()
        if on && land == .de { loadGermanStations() }
    }

    /// Bezig met de Duitse meetpuntenlijst, of de fout van de laatste poging.
    @Published private(set) var germanLoading = false
    @Published private(set) var germanError: String?

    /// Haalt de lijst met Duitse meetpunten als Duitsland aan staat en de lijst er nog niet
    /// is of ouder is dan een week.
    func loadGermanStations() {
        guard landOn(.de), Pegel.needsRefresh, !germanLoading else { return }
        germanLoading = true
        germanError = nil
        Task {
            do {
                try await Pegel.refreshStations()
                germanLoading = false
                Stations.refreshActive(defaults)
                objectWillChange.send()
                chooseStation()
            } catch {
                germanLoading = false
                germanError = AppModel.message(for: error, bron: "PEGELONLINE")
            }
        }
    }

    var keepOn: Bool {
        get { defaults.bool(forKey: "keepOn") }
        set {
            objectWillChange.send()
            defaults.set(newValue, forKey: "keepOn")
            applyKeepScreenOn()
        }
    }

    var sortByName: Bool {
        get { defaults.bool(forKey: "sortByName") }
        set {
            objectWillChange.send()
            defaults.set(newValue, forKey: "sortByName")
        }
    }

    private func applyKeepScreenOn() {
        UIApplication.shared.isIdleTimerDisabled = keepOn
    }

    var hasHome: Bool { !homeLat.isNaN }

    var versionName: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    // MARK: - Meetpunt en locatie

    /// Kiest het meetpunt: vast gekozen, of het dichtstbijzijnde bij de bekende locatie.
    func chooseStation() {
        var st: Stations.Station?
        if autoStation {
            st = hasHome ? Stations.nearest(homeLat, homeLon, includeBare: showBare) : nil
        } else {
            st = Stations.find(defaults.string(forKey: "station"))
            if let s = st, !landOn(s.land) { st = nil }  // land staat uit: niets meer ophalen
            if st == nil && hasHome { st = Stations.nearest(homeLat, homeLon, includeBare: showBare) }
        }
        // Automatisch gekozen meetpunt zonder metingen is al vervangen door een buur: die houden
        if autoStation, let s = st, s === autoReplaced, station != nil { st = station }
        let changed = st !== station
        station = st
        if changed {
            cursorT = nil
            fetchGeneration += 1
            // Uit de cache: de grafiek staat meteen, verversen haalt daarna alleen het nieuwe stuk
            if let st, let cached = Cache.load(st.code, now: AppModel.nowS()) {
                shown = cached
                shownFor = st
            } else {
                shown = WaterData(now: AppModel.nowS())
                shownFor = nil
            }
            // Ook temperatuur en afvoer uit de cache, zodat die regel niet later verschijnt en de
            // grafiek verspringt; fetchExtra haalt ze daarna zo nodig opnieuw op.
            if let st, let cachedExtra = Cache.loadExtra(st.code, now: AppModel.nowS()) {
                extra = cachedExtra
                extraFor = st.code
                extraAskedRws = cachedExtra.temp != nil || !cachedExtra.flows.isEmpty
                extraAskedWind = cachedExtra.wind != nil
            } else {
                extra = nil  // niet even de waarden van het vorige meetpunt
                extraFor = ""
            }
            dataVersion += 1
            statusText = ""
            statusKind = .info
            if station != nil { fetch() }
        }
        if station == nil {
            setStatus(hasLocationPermission ? L("Locatie zoeken… of tik hier om een meetpunt te kiezen")
                      : L("Tik hier om een meetpunt te kiezen"), .warning)
        }
    }

    /// Vast meetpunt kiezen, of nil voor automatisch (dichtstbijzijnde).
    func select(_ st: Stations.Station?) {
        if let st {
            defaults.set(st.code, forKey: "station")
        } else {
            defaults.set("", forKey: "station")
            if location.authorizationStatus == .notDetermined {
                location.requestWhenInUseAuthorization()
            } else {
                updateLocation()
            }
        }
        chooseStation()
    }

    var hasLocationPermission: Bool {
        let s = location.authorizationStatus
        return s == .authorizedWhenInUse || s == .authorizedAlways
    }

    private func updateLocation() {
        guard hasLocationPermission else { return }
        if let l = location.location { setHome(l.coordinate.latitude, l.coordinate.longitude) }
        location.requestLocation()  // daarnaast een verse plaatsbepaling (een keer)
    }

    private func setHome(_ lat: Double, _ lon: Double) {
        homeLat = lat
        homeLon = lon
        Plek.bewaar(lat: lat, lon: lon)
        chooseStation()
    }

    fileprivate func authorizationChanged() {
        if hasLocationPermission {
            updateLocation()
        } else if location.authorizationStatus != .notDetermined && station == nil {
            setStatus(L("Locatie staat uit: tik hier om een meetpunt te kiezen"), .warning)
            showPicker = true
        }
    }

    fileprivate func locationFound(_ l: CLLocation) {
        setHome(l.coordinate.latitude, l.coordinate.longitude)
    }

    // MARK: - Ophalen

    func fetch() {
        guard let requested = station else { return }
        fetching = true
        lastFetch = AppModel.nowS()
        let auto = autoStation, lat = homeLat, lon = homeLon, generation = fetchGeneration
        if !shown.valid { setStatus(L("Gegevens ophalen…"), .info) }
        // Alleen het nieuwe stuk ophalen als de getoonde gegevens bij dit meetpunt horen en vers genoeg zijn
        let bekend: WaterData? = shownFor === requested && shown.valid ? shown : nil
        let prev: WaterData? = Rws.canUpdate(shown, now: AppModel.nowS()) ? bekend : nil
        Task {
            do {
                let n = AppModel.nowS()
                let r: Rws.Result
                if let prev {
                    r = Rws.Result(station: requested, data: try await Rws.update(requested.code, prev: prev, now: n))
                } else {
                    r = try await Rws.fetchWithFallback(requested, auto: auto, lat: lat, lon: lon, now: n,
                                                        bekend: bekend)
                }
                fetching = false
                guard generation == fetchGeneration else { return }  // intussen ander meetpunt gekozen
                autoReplaced = r.station !== requested ? requested : nil
                station = r.station  // automatisch: eventueel een meetpunt met metingen
                shown = r.data
                shownFor = r.station
                Cache.save(Cache.snapshot(r.data, code: r.station.code))
                dataVersion += 1
                now = AppModel.nowS()
                statusText = ""
                statusKind = .info
                fetchExtra()
                herplanMeldingen()
            } catch {
                fetching = false
                guard generation == fetchGeneration else { return }
                setStatus(AppModel.message(for: error, bron: requested.land.bron), .error)
            }
        }
    }

    /// Watertemperatuur, afvoer en wind: hooguit elke 15 minuten, of meteen bij een ander meetpunt
    /// (of als een schakelaar net is aangezet en dat stukje nog ontbreekt).
    private func fetchExtra() {
        guard extraOn, let st = station, !extraFetching else { return }
        // Temperatuur en Rijn/Maas-afvoer komen van Rijkswaterstaat: zeggen niets in België of Duitsland.
        // Wind (Open-Meteo) werkt overal.
        let rws = st.land == .nl && (tempOn || flowOn)
        if !rws && !windOn {
            extra = nil
            extraFor = st.code
            return
        }
        let t = AppModel.nowS()
        let missing = (windOn && !extraAskedWind) || (rws && !extraAskedRws)
        if st.code == extraFor, let e = extra, t - e.fetchedAt < 15 * 60, !missing { return }
        if st.code != extraFor { extra = nil }
        extraFetching = true
        let wind = windOn
        Task {
            async let rwsPart = Extra.fetch(lat: st.lat, lon: st.lon, now: t, rws: rws, wind: false)
            var w: Wind.Info?
            if wind {
                w = await Wind.fetch(lat: st.lat, lon: st.lon)
                // Open-Meteo is meestal veel sneller dan Rijkswaterstaat: de wind alvast tonen
                if station === st, let w {
                    var e = st.code == extraFor ? (extra ?? Extra.Info(fetchedAt: t)) : Extra.Info(fetchedAt: t)
                    e.wind = w
                    extra = e
                    extraFor = st.code
                }
            }
            var info = await rwsPart
            info.wind = w
            extraFetching = false
            guard station === st else {
                fetchExtra()  // ondertussen een ander meetpunt gekozen: dat was overgeslagen
                return
            }
            let empty = info.temp == nil && info.flows.isEmpty && info.wind == nil
            // Niets binnen (geen verbinding): houd wat er al stond, zolang dat niet te oud is
            if empty, extraFor == st.code, let old = extra, t - old.fetchedAt < Cache.extraMaxAgeSeconds { return }
            extra = info
            extraFor = st.code
            extraAskedRws = rws
            extraAskedWind = wind
            if !empty { Cache.saveExtra(info, code: st.code) }
        }
    }

    /// Watertemperatuur onder hoog- en laagwater tonen (standaard aan; de oude instelling "extra" telt mee).
    var tempOn: Bool {
        get { defaults.object(forKey: "extraTemp") as? Bool ?? defaults.object(forKey: "extra") as? Bool ?? true }
        set {
            objectWillChange.send()
            defaults.set(newValue, forKey: "extraTemp")
            if newValue { fetchExtra() }
        }
    }

    /// Rivierafvoer onder hoog- en laagwater tonen (standaard aan; de oude instelling "extra" telt mee).
    var flowOn: Bool {
        get { defaults.object(forKey: "extraFlow") as? Bool ?? defaults.object(forKey: "extra") as? Bool ?? true }
        set {
            objectWillChange.send()
            defaults.set(newValue, forKey: "extraFlow")
            if newValue { fetchExtra() }
        }
    }

    /// Wind bij het meetpunt onder hoog- en laagwater tonen (standaard aan).
    var windOn: Bool {
        get { defaults.object(forKey: "extraWind") as? Bool ?? true }
        set {
            objectWillChange.send()
            defaults.set(newValue, forKey: "extraWind")
            if newValue { fetchExtra() }
        }
    }

    /// Regel met watertemperatuur, afvoer en/of wind onder hoog- en laagwater tonen.
    var extraOn: Bool { tempOn || flowOn || windOn }

    private static func message(for error: Error, bron: String = "Rijkswaterstaat") -> String {
        if let e = error as? Rws.RwsError { return L("Ophalen mislukt ({0})", e.message) }
        if let e = error as? URLError {
            switch e.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: return L("Geen internetverbinding")
            case .timedOut: return L("{0} reageert niet", bron)
            default: break
            }
        }
        return L("Geen verbinding met {0}", bron)
    }

    private func setStatus(_ text: String, _ kind: Kind) {
        statusText = text
        statusKind = kind
    }

    func showToast(_ text: String) {
        toast = text
        toastUntil = Date().timeIntervalSince1970 + 2.5
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard let self, Date().timeIntervalSince1970 >= self.toastUntil else { return }
            self.toast = nil
        }
    }

    // MARK: - Grenzen en alarm

    static let warnOff = 0, warnRws = -1
    static let customMin = -500, customMax = 6000

    static func isCustom(_ mode: Int) -> Bool { mode != warnOff && mode != warnRws }

    /// Grenzen van Rijkswaterstaat voor het huidige meetpunt.
    var rwsLevels: Grenzen.Levels? { Grenzen.levels(station?.code) }

    struct Warning {
        var level = 0       // gehaalde grens (alleen geldig als active)
        var active = false
        var cls = -1        // klasse van Rijkswaterstaat (0..3), of -1
        var low = false     // ondergrens: verlaagde waterstand
        var exceedance = WaterData.Exceedance()

        var color: Color { low ? Theme.low : cls >= 0 ? Theme.classColors[cls] : Theme.err }
    }

    /// Hoogste grens die de meting of de verwachting haalt; anders de ondergrens.
    var warning: Warning {
        var w = Warning()
        guard shown.valid else { return w }
        if AppModel.isCustom(warnMode) {
            let e = shown.checkLevel(warnMode)
            if e.active || e.expected {
                w.exceedance = e
                w.level = warnMode
                w.active = true
            }
        } else if warnMode == AppModel.warnRws, let g = rwsLevels {
            for k in stride(from: 3, through: 0, by: -1) {
                guard let lv = g.upper[k] else { continue }
                let e = shown.checkLevel(lv)
                if e.active || e.expected {
                    w.exceedance = e
                    w.level = lv
                    w.cls = k
                    w.active = true
                    return w
                }
            }
            if let lv = g.low {
                let e = shown.checkBelow(lv)
                if e.active || e.expected {
                    w.exceedance = e
                    w.level = lv
                    w.low = true
                    w.active = true
                }
            }
        }
        return w
    }

    /// Lijn in de grafiek voor een grens.
    struct LevelLine: Equatable {
        let value: Int
        let color: Color
        let dim: Bool
        let text: String
        /// Altijd in beeld (eigen niveau), of alleen als hij binnen het bereik valt.
        let always: Bool
    }

    /// Het eigen niveau, of de grenzen van Rijkswaterstaat (de grafiek toont die alleen als
    /// ze binnen het bereik vallen).
    var levelLines: [LevelLine] {
        let w = warning
        if AppModel.isCustom(warnMode) {
            return [LevelLine(value: warnMode, color: w.active ? w.color : Theme.warn, dim: !w.active,
                              text: L("alarm {0}", Format.signed(display(warnMode))), always: true)]
        }
        guard warnMode == AppModel.warnRws, let g = rwsLevels else { return [] }
        let names = [L("licht verhoogd"), L("verhoogd"), L("hoogwater"), L("extreem")]
        var lines: [LevelLine] = []
        for k in 0..<4 {
            guard let lv = g.upper[k] else { continue }
            let on = w.active && !w.low && w.cls == k
            lines.append(LevelLine(value: lv, color: Theme.classColors[k], dim: !on,
                                   text: "\(names[k]) \(Format.signed(display(lv)))", always: false))
        }
        if let lv = g.low {
            lines.append(LevelLine(value: lv, color: Theme.low, dim: !(w.active && w.low),
                                   text: L("verlaagd {0}", Format.signed(display(lv))), always: false))
        }
        return lines
    }

    /// Alarm kiezen: 0 = uit, 1 = grenzen van Rijkswaterstaat, 2 = eigen niveau.
    func setWarnKind(_ kind: Int) {
        if kind == 2 && !AppModel.isCustom(warnMode) && defaults.object(forKey: "warnCustom") == nil,
           shown.valid, shown.lastMeasurement != WaterData.noValue {
            // Eerste keer eigen niveau: iets boven de huidige stand
            customLevel = Int((Double(shown.lastMeasurement) / 10).rounded(.down)) * 10 + 50
            if customLevel == 0 || customLevel == -1 { customLevel = 10 }
        }
        setWarnMode(kind == 0 ? AppModel.warnOff : kind == 1 ? AppModel.warnRws : customLevel)
    }

    var warnKind: Int { warnMode == AppModel.warnOff ? 0 : warnMode == AppModel.warnRws ? 1 : 2 }

    /// Eigen niveau 10 cm hoger of lager.
    func stepCustom(_ dir: Int) {
        guard AppModel.isCustom(warnMode) else { return }
        var lvl = warnMode + dir * 10
        if lvl == 0 { lvl = dir > 0 ? 10 : -10 }  // 0 betekent "uit"
        setWarnMode(max(AppModel.customMin, min(AppModel.customMax, lvl)))
    }

    private func setWarnMode(_ mode: Int) {
        warnMode = mode
        defaults.set(mode, forKey: "warn")
        if AppModel.isCustom(mode) {
            customLevel = mode
            defaults.set(mode, forKey: "warnCustom")
        }
        herplanMeldingen()
    }

    var warnLabel: String { Format.signed(display(customLevel)) }

    var warnSub: String {
        switch warnKind {
        case 1:
            guard let g = rwsLevels else { return L("Rijkswaterstaat heeft geen grenzen voor dit meetpunt") }
            var parts: [String] = []
            if let lv = g.low { parts.append(L("onder {0}", Format.signed(display(lv)))) }
            let up = g.upper.compactMap { $0 }.map { Format.signed(display($0)) }
            if !up.isEmpty { parts.append(L("boven {0}", up.joined(separator: " / "))) }
            return L("Grenzen van Rijkswaterstaat: {0}", parts.joined(separator: ", "))
        case 2: return L("Eigen grens in {0}, als lijn in de grafiek", unitShown)
        default: return L("Geen waarschuwing")
        }
    }

    // MARK: - Nachtmodus

    func setNightMode(_ mode: Int) {
        nightMode = max(0, min(2, mode))
        defaults.set(nightMode, forKey: "night")
    }

    /// Scherm nu rood en gedimd?
    var nightActive: Bool { nightMode == 1 || (nightMode == 2 && systemDark) }

    private func refreshSystemDark() {
        let d = AppModel.readSystemDark()
        if d != systemDark { systemDark = d }
    }

    /// Donker thema van de telefoon. De app zelf staat altijd op donker, dus niet via de
    /// omgeving van SwiftUI maar via het scherm.
    private static func readSystemDark() -> Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let screen = scenes.first?.screen { return screen.traitCollection.userInterfaceStyle == .dark }
        return UITraitCollection.current.userInterfaceStyle == .dark
    }

    /// Het donkere thema is veranderd (melding van het scherm).
    func systemAppearanceChanged() { refreshSystemDark() }

    // MARK: - Status

    var status: (String, Color) {
        if let toast { return (toast, Theme.dim) }
        let ageMin = (now - shown.lastMeasurementTime) / 60
        if statusKind != .info || !shown.valid || shown.lastMeasurement == WaterData.noValue {
            let text = !statusText.isEmpty ? statusText : (shown.valid ? L("geen actuele meting") : "")
            let color = statusKind == .error ? Theme.err : statusKind == .warning ? Theme.warn : Theme.dim
            // Geen verbinding: ook zeggen hoe oud de getoonde waterstand is, anders lijkt hij van nu
            if shown.valid, !text.isEmpty, shown.lastMeasurement != WaterData.noValue, ageMin > 25 {
                return (text + "\n" + Format.staleData(shown.lastMeasurementTime, ageMin: ageMin), color)
            }
            return (text, color)
        }
        let t = Format.clock(shown.lastMeasurementTime)
        if ageMin > 25 { return (Format.staleData(shown.lastMeasurementTime, ageMin: ageMin), Theme.warn) }
        // Grens gehaald of verwacht: tijd van de meting plus de melding, zonder waterstand
        // (die staat al groot in beeld en in de grafiek)
        let w = warning
        if w.active {
            let what = w.low ? L("Verlaagde waterstand")
                : w.cls >= 0 ? Theme.classNames[w.cls] : L("Boven {0}", Format.signed(display(w.level)))
            let text = w.exceedance.active ? "\(t) \(Format.dot) \(what)"
                : "\(t) \(Format.dot) " + L("{0} om {1}", what, dayClock(w.exceedance.time))
            return (text, w.color)
        }
        if let station, hasHome {
            return ("\(t) \(Format.dot) \(Format.km(Stations.distanceKm(homeLat, homeLon, station))) km", Theme.dim)
        }
        return (L("gemeten om {0}", t), Theme.dim)
    }

    // MARK: - Venster van de grafiek

    private static func clampHours(_ h: Int) -> Int { max(1, min(maxHours, h)) }

    /// Volgende (dir > 0) of vorige stand uit `hourSteps`.
    static func stepHours(_ h: Int, _ dir: Int) -> Int {
        if dir > 0 { return hourSteps.first { $0 > h } ?? maxHours }
        return hourSteps.last { $0 < h } ?? 1
    }

    func setWindow(_ back: Int, _ ahead: Int) {
        hoursBack = AppModel.clampHours(back)
        hoursAhead = AppModel.clampHours(ahead)
        defaults.set(hoursBack, forKey: "back2")
        defaults.set(hoursAhead, forKey: "ahead2")
        resetView()
    }

    private static var dataBackH: Double { Double(WaterData.nowSlot) / Double(WaterData.slotsPerHour) }

    private static var dataAheadH: Double {
        Double(WaterData.gridSlots - 1 - WaterData.nowSlot) / Double(WaterData.slotsPerHour)
    }

    /// Zet het zichtbare venster (na zoomen of schuiven met twee vingers).
    func setViewWindow(from: Double, span: Double) {
        let sp = max(AppModel.minSpanH, min(AppModel.maxSpanH, span))
        setView(from, from + sp)
    }

    /// Zoomt met factor `scale` (groter = inzoomen) rond het tijdstip `focus` (uren t.o.v. nu).
    func zoomBy(_ scale: Double, focus: Double) {
        guard scale > 0 else { return }
        let span = viewTo - viewFrom
        let newSpan = max(AppModel.minSpanH, min(AppModel.maxSpanH, span / scale))
        let k = newSpan / span
        setView(focus - (focus - viewFrom) * k, focus + (viewTo - focus) * k)
    }

    /// Schuift het venster `hours` uur op (positief = later).
    func panBy(_ hours: Double) {
        setView(viewFrom + hours, viewTo + hours)
    }

    private func setView(_ f: Double, _ t: Double) {
        var from = f, to = t
        let span = to - from
        if from < -AppModel.dataBackH {
            from = -AppModel.dataBackH
            to = from + span
        }
        if to > AppModel.dataAheadH {
            to = AppModel.dataAheadH
            from = max(-AppModel.dataBackH, to - span)
        }
        viewFrom = from
        viewTo = to
    }

    /// Terug naar het standaardvenster uit de instellingen, cursor weg.
    func resetView() {
        viewFrom = -Double(hoursBack)
        viewTo = Double(hoursAhead)
        cursorT = nil
    }

    /// Cursorlijn op een tijdstip (uren t.o.v. nu), binnen het venster.
    func setCursor(_ hours: Double) {
        cursorT = max(viewFrom, min(viewTo, hours))
    }

    /// Knop "Nu" tonen: venster verschoven/gezoomd of cursor geplaatst.
    var showNow: Bool { isMoved || cursorT != nil }

    /// Wijkt het venster af van de standaard (geschoven of gezoomd)?
    var isMoved: Bool {
        abs(viewFrom + Double(hoursBack)) > 0.05 || abs(viewTo - Double(hoursAhead)) > 0.05
    }

    /// Slot van de cursorlijn: door de gebruiker geplaatst (binnen het venster), of bij een
    /// verschoven venster op de plek waar "nu" in het standaardvenster staat. -1 als er geen
    /// cursor is of hij op nu staat (dan geldt de actuele meting).
    var cursorLineSlot: Int {
        guard shown.valid else { return -1 }
        let h: Double
        if let c = cursorT {
            h = max(viewFrom, min(viewTo, c))
        } else if isMoved {
            let frac = Double(hoursBack) / Double(hoursBack + hoursAhead)
            h = viewFrom + frac * (viewTo - viewFrom)
        } else {
            return -1
        }
        let slot = Int((Double(WaterData.nowSlot) + h * Double(WaterData.slotsPerHour)).rounded())
        return max(0, min(WaterData.gridSlots - 1, slot))
    }

    /// Slot waar het grote getal bij hoort, of -1 voor de actuele meting (ook als de cursor
    /// binnen 10 minuten van nu staat).
    var cursorSlot: Int {
        let s = cursorLineSlot
        if s < 0 || abs(s - WaterData.nowSlot) <= 1 { return -1 }
        return s
    }

    // MARK: - Ander meetpunt

    /// Veeg over naam of getal: het volgende (dir = +1, verder weg) of vorige meetpunt in de
    /// lijst op afstand. Het gekozen meetpunt staat daarna vast.
    func stationStep(_ dir: Int) {
        guard let st = station, hasHome else {
            showToast(L("Locatie onbekend: kies een meetpunt in de lijst"))
            return
        }
        let list = Stations.byDistance(homeLat, homeLon).filter { $0.full || showBare || $0 === st }
        guard let at = list.firstIndex(where: { $0 === st }) else { return }
        let to = at + dir
        guard to >= 0 && to < list.count else {
            showToast(dir > 0 ? L("Geen verder meetpunt") : L("Dit is het dichtstbijzijnde meetpunt"))
            return
        }
        select(list[to])
    }

    /// Tijdstip van de cursor, met dag als het niet vandaag is ("za 14:20").
    func cursorLabel(_ slot: Int) -> String { dayClock(shown.timeOf(slot)) }

    /// Tijd, met dag als het niet vandaag is ("za 14:20").
    func dayClock(_ t: Int) -> String {
        let clock = Format.clock(t)
        let cal = Calendar.current
        if cal.isDate(Date(timeIntervalSince1970: TimeInterval(t)), inSameDayAs: Date()) { return clock }
        return Format.weekday(t) + " " + clock
    }
}

extension AppModel: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.authorizationChanged() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let l = locations.last else { return }
        Task { @MainActor in self.locationFound(l) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Geen plaatsbepaling: de laatst bekende locatie blijft gelden
    }
}
