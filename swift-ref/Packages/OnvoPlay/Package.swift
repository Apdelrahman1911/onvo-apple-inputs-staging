// swift-tools-version: 6.0
import PackageDescription

// The native ONVO game SDK: everything the browser player does outside the game frame,
// without UIKit or WebKit, so that all of it is tested on Linux and macOS.
let package = Package(
    name: "OnvoPlay",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "OnvoPlay", targets: ["OnvoPlay"])],
    targets: [
        .target(name: "OnvoPlay", resources: [.copy("Resources/bridge.js"), .copy("Resources/boot.js"), .copy("Resources/files.js")]),
        .testTarget(name: "OnvoPlayTests", dependencies: ["OnvoPlay"], resources: [.copy("Vectors")]),
    ],
    swiftLanguageModes: [.v6]
)
