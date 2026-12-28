// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OnvoSwiftRef",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "ONVO", targets: ["ONVO"]),
    ],
    targets: [
        .target(
            name: "OnvoPlay",
            path: "swift-ref/Packages/OnvoPlay/Sources/OnvoPlay",
            resources: [
                .copy("Resources/bridge.js"),
                .copy("Resources/boot.js"),
                .copy("Resources/files.js"),
            ]
        ),
        .target(
            name: "MindwireChatCore",
            path: "swift-ref/LocalStubs/MindwireChatCore"
        ),
        .target(
            name: "MindwireChatKit",
            dependencies: ["MindwireChatCore"],
            path: "swift-ref/LocalStubs/MindwireChatKit"
        ),
        .target(
            name: "ONVO",
            dependencies: ["OnvoPlay", "MindwireChatCore", "MindwireChatKit"],
            path: "swift-ref",
            exclude: [
                "Packages",
                "LocalStubs",
                "Sources/App/Info.plist",
                "Sources/App/Onvo.entitlements",
                "Sources/App/PrivacyInfo.xcprivacy",
                "Sources/Resources",
            ],
            sources: ["Sources", "Shared"],
            swiftSettings: [
                .define("DEBUG", .when(configuration: .debug)),
            ]
        ),
    ]
)
