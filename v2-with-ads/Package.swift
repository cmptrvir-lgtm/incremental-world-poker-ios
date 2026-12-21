// swift-tools-version:5.9
import PackageDescription

// IWPEngine  = pure-Foundation game core (unchanged from v1)
// IWPAdPolicy = pure-Foundation ad rules: config model + cadence / cooldown / cap logic.
// Neither target links the Google Mobile Ads SDK, so both build and test on Linux and macOS.
// The SDK itself is added to the *app* target (see project.yml / the Xcode project).
let package = Package(
    name: "IWPEngine",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "IWPEngine", targets: ["IWPEngine"]),
        .library(name: "IWPAdPolicy", targets: ["IWPAdPolicy"])
    ],
    targets: [
        .target(name: "IWPEngine", path: "Sources/IWPEngine"),
        .target(name: "IWPAdPolicy", path: "Sources/IWPAdPolicy"),
        .testTarget(
            name: "IWPEngineTests",
            dependencies: ["IWPEngine"],
            path: "Tests/IWPEngineTests"
        ),
        .testTarget(
            name: "IWPAdPolicyTests",
            dependencies: ["IWPAdPolicy", "IWPEngine"],
            path: "Tests/IWPAdPolicyTests"
        )
    ]
)
