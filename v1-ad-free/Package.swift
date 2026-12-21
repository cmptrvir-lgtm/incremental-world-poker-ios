// swift-tools-version:5.9
import PackageDescription

// IWPEngine is the pure-Foundation game core (no UIKit / SwiftUI), so it builds and
// tests on Linux as well as in Xcode. The iOS app target imports it as a local package.
let package = Package(
    name: "IWPEngine",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "IWPEngine", targets: ["IWPEngine"])
    ],
    targets: [
        .target(name: "IWPEngine", path: "Sources/IWPEngine"),
        .testTarget(
            name: "IWPEngineTests",
            dependencies: ["IWPEngine"],
            path: "Tests/IWPEngineTests"
        )
    ]
)
