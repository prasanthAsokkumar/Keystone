// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Keystone",
    platforms: [.macOS(.v26), .iOS(.v18)],
    // The iPhone app (src/KeystonePhone) uses the same rules.
    products: [.library(name: "KeystoneKit", targets: ["KeystoneKit"])],
    targets: [
        // Rules and data logic with no SwiftUI, so tests run without the app.
        .target(name: "KeystoneKit", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(
            name: "Keystone",
            dependencies: ["KeystoneKit"],
            // App code runs on the main thread unless you say otherwise.
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "KeystoneKitTests", dependencies: ["KeystoneKit"], resources: [.copy("Fixtures")]),
    ]
)
