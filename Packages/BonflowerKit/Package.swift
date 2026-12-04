// swift-tools-version: 5.9
// BonflowerKit: everything the host app and the widget share (API client, models, the "today" summary, sign-in
// storage, colors). Foundation-only at its core so `swift test` runs on any Mac without a simulator, and so a later
// full SwiftUI app can reuse it unchanged.
import PackageDescription

let package = Package(
    name: "BonflowerKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "BonflowerKit", targets: ["BonflowerKit"])],
    targets: [
        .target(name: "BonflowerKit"),
        .testTarget(name: "BonflowerKitTests", dependencies: ["BonflowerKit"], resources: [.copy("Fixtures")]),
    ]
)
