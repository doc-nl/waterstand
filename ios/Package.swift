// swift-tools-version:5.10
// Unit tests voor de logica van de iOS-app, zonder simulator: `swift test` in deze map, of open
// Package.swift in Xcode en druk op ⌘U. De app zelf bouw je nog steeds met Waterstand.xcodeproj;
// dit pakket compileert alleen de bestanden zonder SwiftUI/UIKit opnieuw voor de Mac.
import PackageDescription

let package = Package(
    name: "WaterstandTests",
    platforms: [.macOS(.v14), .iOS(.v17)],
    targets: [
        .target(
            name: "WaterstandCore",
            path: "Waterstand",
            exclude: [
                "Assets.xcassets", "WaterstandApp.swift", "AppModel.swift", "ContentView.swift",
                "ChartView.swift", "ExtraView.swift", "MoonScreen.swift", "MoonViews.swift",
                "SettingsView.swift", "StationPickerView.swift", "Theme.swift", "VaarplannerView.swift",
                "Changelog.swift", "InfoView.swift", "StationMapView.swift", "InfoPlist.xcstrings",
                "GetijKalenderView.swift", "AppModel+Alat.swift", "Sluitknop.swift", "Toegankelijkheid.swift", "Spraak.swift", "Meldingen.swift", "AppModel+Melding.swift",
                "AppShortcuts.xcstrings", "Localizable.xcstrings", "PrivacyInfo.xcprivacy",
            ]
        ),
        .testTarget(
            name: "WaterstandCoreTests",
            dependencies: ["WaterstandCore"],
            path: "WaterstandTests"
        ),
    ]
)
