// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VibeEditorFeature",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(
            name: "VibeEditorFeature",
            targets: ["VibeEditorFeature"]
        ),
    ],
    dependencies: [
        .package(path: "../CoreDomain"),
        .package(path: "../DSKit"),
    ],
    targets: [
        .target(
            name: "VibeEditorFeature",
            // Two dependencies, and both are load-bearing in a way the manifest is the only
            // place that can enforce: `CoreDomain` for the values and the `VibePersisting`
            // port, `DSKit` for the controls and the toast stack. No `CorePersistence` —
            // a feature package that could see `PPVibe` would be free to write storage
            // directly, and the whole point of the port is that it cannot.
            dependencies: [
                "CoreDomain",
                "DSKit",
            ],
            path: "Sources/VibeEditorFeature"
        ),
        .testTarget(
            name: "VibeEditorFeatureTests",
            dependencies: [
                "VibeEditorFeature",
                "CoreDomain",
            ],
            path: "Tests/VibeEditorFeatureTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
