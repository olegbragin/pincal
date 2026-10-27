// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CorePersistence",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(
            name: "CorePersistence",
            targets: [
                "CorePersistence",
            ]
        ),
    ],
    dependencies: [
        .package(
            url: "https://github.com/objectbox/objectbox-swift-spm",
            from: "5.3.0"
        ),
        // `CoreDomain`, so this package can conform to the ports declared there —
        // `VibePersisting` is the first one whose conformance lives here rather than in the app
        // target. The dependency points the same way the calendar one does (domain above,
        // storage below); `CoreDomain` depends on nothing, so there is no cycle.
        .package(path: "../CoreDomain"),
    ],
    targets: [
        .target(
            name: "CorePersistence",
            dependencies: [
                .product(name: "ObjectBox.xcframework", package: "objectbox-swift-spm"),
                "CoreDomain",
            ],
            path: "Sources/CorePersistence"
        ),
        .testTarget(
            name: "CorePersistenceTests",
            dependencies: [
                "CorePersistence",
                .product(name: "ObjectBox.xcframework", package: "objectbox-swift-spm"),
                "CoreDomain",
            ],
            path: "Tests/CorePersistenceTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
