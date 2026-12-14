// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "WindCore",
    platforms: [.iOS(.v18), .watchOS(.v11), .macOS(.v15)],
    products: [
        .library(name: "WindCore", targets: ["WindCore"]),
    ],
    targets: [
        .target(
            name: "WindCore",
            resources: [.copy("Resources/payload-reference.json"), .copy("Resources/sail-7Q2K.json"), .copy("Resources/sail-7Q2K-raw.json"), .copy("Resources/sail-7Q2K.gpx"), .copy("PrivacyInfo.xcprivacy")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "WindCoreTests",
            dependencies: ["WindCore"],
            resources: [.copy("Resources/payload-reference.json"), .copy("Resources/charts"), .copy("Resources/sail-7Q2K.json"), .copy("Resources/sail-7Q2K-frames.json"), .copy("Resources/sail-7Q2K-raw.json"), .copy("Resources/sail-7Q2K.gpx"), .copy("Resources/sail-7Q2K-gpx.json"), .copy("Resources/text2sail-index.html"), .copy("Resources/sailable-cases.json"), .copy("Resources/next-sail-lines.json")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
