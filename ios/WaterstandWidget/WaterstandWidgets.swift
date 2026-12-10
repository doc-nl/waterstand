import SwiftUI
import WidgetKit

/// De widgets van Waterstand: klein met alleen de waterstand, klein met een grafiekje, en breed
/// met waterstand, grafiek en het volgende hoog- en laagwater. Elke widget heeft een eigen
/// meetpunt (automatisch het dichtstbijzijnde, of vast gekozen).
@main
struct WaterstandWidgets: WidgetBundle {
    var body: some Widget {
        GetalWidget()
        GrafiekWidget()
        BreedWidget()
    }
}

struct GetalWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "waterstand.getal", intent: MeetpuntIntent.self,
                               provider: WaterProvider<MeetpuntIntent>()) { entry in
            GetalView(entry: entry)
                .containerBackground(Theme.bg, for: .widget)
                .widgetURL(entry.openURL)
        }
        .configurationDisplayName("Waterstand")
        .description("De laatst gemeten waterstand met de trend.")
        .supportedFamilies([.systemSmall])
    }
}

struct GrafiekWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "waterstand.grafiek", intent: GrafiekIntent.self,
                               provider: WaterProvider<GrafiekIntent>()) { entry in
            KleineGrafiekView(entry: entry)
                .containerBackground(Theme.bg, for: .widget)
                .widgetURL(entry.openURL)
        }
        .configurationDisplayName("Grafiek")
        .description("Gemeten, verwachting en astronomisch getij rond nu.")
        .supportedFamilies([.systemSmall])
    }
}

struct BreedWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "waterstand.breed", intent: GrafiekIntent.self,
                               provider: WaterProvider<GrafiekIntent>()) { entry in
            BreedView(entry: entry)
                .containerBackground(Theme.bg, for: .widget)
                .widgetURL(entry.openURL)
        }
        .configurationDisplayName("Waterstand en grafiek")
        .description("Waterstand, grafiek en het volgende hoog- en laagwater.")
        .supportedFamilies([.systemMedium])
    }
}
