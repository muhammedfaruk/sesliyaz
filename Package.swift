// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SesliYaz",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "SesliYaz", swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
