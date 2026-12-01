// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Soffit",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Soffit",
            path: "Sources/Soffit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
