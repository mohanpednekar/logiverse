// swift-tools-version:6.3
import PackageDescription

let package = Package(
    name: "LogiverseWeb",
    dependencies: [
        .package(path: "../PuzzleCore"),
        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", exact: "0.65.0")
    ],
    targets: [
        .executableTarget(
            name: "LogiverseWeb",
            dependencies: [.product(name: "PuzzleCore", package: "PuzzleCore"), .product(name: "JavaScriptKit", package: "JavaScriptKit")],
            swiftSettings: [.enableExperimentalFeature("Extern"), .swiftLanguageMode(.v5)],
            plugins: [.plugin(name: "BridgeJS", package: "JavaScriptKit")]
        )
    ]
)
