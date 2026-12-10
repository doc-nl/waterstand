import SwiftUI

@main
struct WaterstandApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .onOpenURL { model.openWidgetURL($0) }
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
