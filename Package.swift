// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Mulo",
    platforms: [.macOS("15.0")],
    targets: [
        .target(
            name: "MuloCore",
            path: "Sources/MuloCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "Mulo",
            dependencies: ["MuloCore"],
            path: "Sources/Mulo",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "MuloCoreTests",
            dependencies: ["MuloCore"],
            path: "Tests/MuloCoreTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
