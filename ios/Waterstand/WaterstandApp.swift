import SwiftUI
import UserNotifications

@main
struct WaterstandApp: App {
    @StateObject private var model = AppModel()

    init() {
        UNUserNotificationCenter.current().delegate = MeldingDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .onAppear {
                    model.syncAlatWidgets()
                    model.syncTaalWidgets()
                    Voorlezen.zetTaal()
                }
                .onChange(of: model.taalKeuze) { Voorlezen.zetTaal() }
                .onOpenURL { model.openWidgetURL($0) }
        }
        // Pushmelding bij een grens: op de achtergrond verversen en de meldingen opnieuw inplannen
        .backgroundTask(.appRefresh(Meldingen.taakID)) {
            await Meldingen.achtergrond()
        }
    }
}

extension AppModel {
    /// Tik op een widget: "waterstand://meetpunt/<code>" opent dat meetpunt (vast gekozen),
    /// "waterstand://open" (widget met automatisch meetpunt) opent alleen de app.
    func openWidgetURL(_ url: URL) {
        guard url.scheme == "waterstand", url.host == "meetpunt",
              let st = Stations.find(url.lastPathComponent), st !== station else { return }
        select(st)
    }
}
