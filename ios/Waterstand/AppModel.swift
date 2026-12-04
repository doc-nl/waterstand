import CoreLocation
import SwiftUI
import UIKit

/// Toestand van de app: meetpunt, locatie, gegevens, instellingen en het zichtbare venster
/// van de grafiek. Zelfde logica als MainActivity.java van de Android-app.
@MainActor
final class AppModel: NSObject, ObservableObject {
    static let maker = "Marc Elvery"
    static let repoURL = URL(string: "https://github.com/doc-nl/waterstand-esp32")!

    private static let refreshS = 5 * 60  // Rijkswaterstaat meet elke 10 minuten
    private static let retryS = 60
    static let presets = [(3, 3), (6, 6), (12, 12), (24, 24)]
    static let maxHours = 24
    static let minSpanH = 1.0, maxSpanH = 48.0

    enum Kind { case info, warning, error }

    private let defaults = UserDefaults.standard
    private let location = CLLocationManager()

    @Published private(set) var shown = WaterData(now: AppModel.nowS())
    @Published private(set) var dataVersion = 0
    @Published private(set) var station: Stations.Station?
    private var autoReplaced: Stations.Station?  // dichtstbijzijnde meetpunt dat geen metingen gaf
    @Published private(set) var homeLat = Double.nan
    @Published private(set) var homeLon = Double.nan
    @Published private(set) var hoursBack = 6
    @Published private(set) var hoursAhead = 6
    @Published private(set) var warnMode = -1  // -1 = grenzen van RWS, 0 = uit, anders eigen niveau
    @Published private(set) var statusText = ""
    @Published private(set) var statusKind = Kind.info
    @Published private(set) var toast: String?
    private var toastUntil = 0.0
    @Published private(set) var fetching = false
    private var lastFetch = 0
    private var fetchGeneration = 0
    @Published private(set) var now = AppModel.nowS()

    /// Zichtbaar venster in uren t.o.v. nu (negatief = verleden).
    @Published private(set) var viewFrom = -6.0
    @Published private(set) var viewTo = 6.0

    @Published var showSettings = false
    @Published var showPicker = false
    @Published var showMoon = false

    private var tickTask: Task<Void, Never>?

    nonisolated static func nowS() -> Int { Int(Date().timeIntervalSince1970) }

    override init() {
        super.init()
        hoursBack = AppModel.clampHours(defaults.object(forKey: "back") as? Int ?? 6)
        hoursAhead = AppModel.clampHours(defaults.object(forKey: "ahead") as? Int ?? 6)
        warnMode = defaults.object(forKey: "warn") as? Int ?? -1
        if defaults.object(forKey: "lat") != nil {
            homeLat = defaults.double(forKey: "lat")
            homeLon = defaults.double(forKey: "lon")
        }
        viewFrom = -Double(hoursBack)
        viewTo = Double(hoursAhead)
        location.delegate = self
        location.desiredAccuracy = kCLLocationAccuracyKilometer
        applyKeepScreenOn()
        chooseStation()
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
        if hasLocationPermission { updateLocation() }
    }

    func pause() {
        tickTask?.cancel()
        tickTask = nil
    }

    private func tick() {
        now = AppModel.nowS()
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
            if st == nil && hasHome { st = Stations.nearest(homeLat, homeLon, includeBare: showBare) }
        }
        // Automatisch gekozen meetpunt zonder metingen is al vervangen door een buur: die houden
        if autoStation, let s = st, s === autoReplaced, station != nil { st = station }
        let changed = st !== station
        station = st
        if changed {
            fetchGeneration += 1
            shown = WaterData(now: AppModel.nowS())
            dataVersion += 1
            statusText = ""
            statusKind = .info
            if station != nil { fetch() }
        }
        if station == nil {
            setStatus(hasLocationPermission ? "Locatie zoeken… of tik hier om een meetpunt te kiezen"
                      : "Tik hier om een meetpunt te kiezen", .warning)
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
        defaults.set(lat, forKey: "lat")
        defaults.set(lon, forKey: "lon")
        chooseStation()
    }

    fileprivate func authorizationChanged() {
        if hasLocationPermission {
            updateLocation()
        } else if location.authorizationStatus != .notDetermined && station == nil {
            setStatus("Locatie staat uit: tik hier om een meetpunt te kiezen", .warning)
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
        if !shown.valid { setStatus("Gegevens ophalen…", .info) }
        Task {
            do {
                let r = try await Rws.fetchWithFallback(requested, auto: auto, lat: lat, lon: lon,
                                                        now: AppModel.nowS())
                fetching = false
                guard generation == fetchGeneration else { return }  // intussen ander meetpunt gekozen
                autoReplaced = r.station !== requested ? requested : nil
                station = r.station  // automatisch: eventueel een meetpunt met metingen
                shown = r.data
                dataVersion += 1
                now = AppModel.nowS()
                statusText = ""
                statusKind = .info
            } catch {
                fetching = false
                guard generation == fetchGeneration else { return }
                setStatus(AppModel.message(for: error), .error)
            }
        }
    }

    private static func message(for error: Error) -> String {
        if let e = error as? Rws.RwsError { return "Ophalen mislukt (\(e.message))" }
        if let e = error as? URLError {
            switch e.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: return "Geen internetverbinding"
            case .timedOut: return "Rijkswaterstaat reageert niet"
            default: break
            }
        }
        return "Geen verbinding met Rijkswaterstaat"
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

    // MARK: - Grenzen

    struct Warning {
        var level = 0  // 0 = geen
        var cls = -1   // klasse van Rijkswaterstaat, of -1 voor een eigen niveau
        var exceedance = WaterData.Exceedance()

        var color: Color { cls >= 0 ? Theme.classColors[cls] : Theme.err }
    }

    /// Actieve grens (de hoogste die gehaald wordt) en de klasse ervan.
    var warning: Warning {
        var w = Warning()
        if shown.valid && warnMode > 0 {
            let e = shown.checkLevel(warnMode)
            if e.active || e.expected {
                w.exceedance = e
                w.level = warnMode
            }
        } else if shown.valid && warnMode < 0, let g = station?.grenzen {
            for k in stride(from: 3, through: 0, by: -1) where g[k] != 0 {
                let e = shown.checkLevel(g[k])
                if e.active || e.expected {
                    w.exceedance = e
                    w.level = g[k]
                    w.cls = k
                    break
                }
            }
        }
        return w
    }

    private static let warnMin = 50, warnFirst = 200, warnMax = 500, warnStep = 10

    var warnLabel: String {
        if warnMode < 0 { return "RWS" }
        if warnMode == 0 { return "uit" }
        return Format.signed(warnMode)
    }

    var warnSub: String {
        if warnMode < 0 {
            guard let g = station?.grenzen else { return "Grenzen van Rijkswaterstaat (niet voor dit meetpunt)" }
            var s = "Grenzen van Rijkswaterstaat:"
            for k in 0..<4 where g[k] != 0 { s += (k == 0 ? " " : " / ") + Format.signed(g[k]) }
            return s
        }
        if warnMode == 0 { return "Geen waarschuwing" }
        return "Melding als het water \(Format.signed(warnMode)) cm NAP haalt"
    }

    /// Volgorde met − en +: uit, eigen niveau 50..500, RWS.
    func stepWarn(_ dir: Int) {
        var v: Int
        if warnMode < 0 {
            v = dir < 0 ? AppModel.warnMax : -1
        } else if warnMode == 0 {
            v = dir > 0 ? AppModel.warnFirst : 0
        } else {
            v = warnMode + dir * AppModel.warnStep
            if v < AppModel.warnMin { v = 0 }
            if v > AppModel.warnMax { v = -1 }
        }
        warnMode = v
        defaults.set(v, forKey: "warn")
    }

    // MARK: - Status

    var status: (String, Color) {
        if let toast { return (toast, Theme.dim) }
        if statusKind != .info || !shown.valid || shown.lastMeasurement == WaterData.noValue {
            let text = !statusText.isEmpty ? statusText : (shown.valid ? "geen actuele meting" : "")
            let color = statusKind == .error ? Theme.err : statusKind == .warning ? Theme.warn : Theme.dim
            return (text, color)
        }
        let w = warning
        if w.level != 0 {
            let what = w.cls >= 0 ? Theme.classNames[w.cls] : "Boven " + Format.signed(w.level)
            let d = Format.dot
            let peak = Format.signed(w.exceedance.peak)
            let text = w.exceedance.active ? "\(what) \(d) max \(peak)"
                : "\(what) om \(Format.clock(w.exceedance.time)) \(d) max \(peak)"
            return (text, w.color)
        }
        let t = Format.clock(shown.lastMeasurementTime)
        let ageMin = (now - shown.lastMeasurementTime) / 60
        if ageMin > 25 { return ("Data van \(t) \(Format.dot) \(ageMin) min oud", Theme.warn) }
        if let station, hasHome {
            return ("\(t) \(Format.dot) \(Format.km(Stations.distanceKm(homeLat, homeLon, station))) km", Theme.dim)
        }
        return ("gemeten om \(t)", Theme.dim)
    }

    // MARK: - Venster van de grafiek

    private static func clampHours(_ h: Int) -> Int { max(1, min(maxHours, h)) }

    func setWindow(_ back: Int, _ ahead: Int) {
        hoursBack = AppModel.clampHours(back)
        hoursAhead = AppModel.clampHours(ahead)
        defaults.set(hoursBack, forKey: "back")
        defaults.set(hoursAhead, forKey: "ahead")
        resetView()
    }

    /// Tik op de grafiek: volgende vaste zoomstand.
    func nextPreset() {
        var next = 0
        for (i, p) in AppModel.presets.enumerated() where p.0 == hoursBack && p.1 == hoursAhead {
            next = (i + 1) % AppModel.presets.count
            break
        }
        setWindow(AppModel.presets[next].0, AppModel.presets[next].1)
        showToast("\(hoursBack) uur terug \(Format.dot) \(hoursAhead) uur vooruit")
    }

    private static var dataBackH: Double { Double(WaterData.nowSlot) / Double(WaterData.slotsPerHour) }

    private static var dataAheadH: Double {
        Double(WaterData.gridSlots - 1 - WaterData.nowSlot) / Double(WaterData.slotsPerHour)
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

    /// Terug naar het standaardvenster uit de instellingen.
    func resetView() {
        viewFrom = -Double(hoursBack)
        viewTo = Double(hoursAhead)
    }

    /// Wijkt het venster af van de standaard (geschoven of gezoomd)?
    var isMoved: Bool {
        abs(viewFrom + Double(hoursBack)) > 0.05 || abs(viewTo - Double(hoursAhead)) > 0.05
    }

    /// Slot onder de cursor: vaste plek in het venster, waar "nu" in het standaardvenster staat
    /// (zoals op het 4.3B-scherm). -1 als het venster niet verschoven is (dan geldt nu).
    var cursorSlot: Int {
        guard isMoved, shown.valid else { return -1 }
        let frac = Double(hoursBack) / Double(hoursBack + hoursAhead)
        let h = viewFrom + frac * (viewTo - viewFrom)
        let slot = Int((Double(WaterData.nowSlot) + h * Double(WaterData.slotsPerHour)).rounded())
        return max(0, min(WaterData.gridSlots - 1, slot))
    }

    /// Tijdstip van de cursor, met dag als het niet vandaag is ("za 14:20").
    func cursorLabel(_ slot: Int) -> String {
        let t = shown.timeOf(slot)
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
