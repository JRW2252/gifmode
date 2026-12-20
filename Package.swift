// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "gifmode",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "gifmode",
            path: "Sources/gifmode",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "gifmodeTests",
            dependencies: ["gifmode"],
            path: "Tests/gifmodeTests",
            resources: [.copy("Fixtures")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
