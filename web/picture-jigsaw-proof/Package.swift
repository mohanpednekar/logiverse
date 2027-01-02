// swift-tools-version:6.3
import PackageDescription

// Test-only package: the ordinary PuzzallKit and web package pins are unchanged.
let package = Package(
    name: "PictureJigsawProof",
    dependencies: [
        .package(url: "https://github.com/Mohan-Pednekar-Studio/puzzlecore.git",
                 revision: "eca562f252a13466415851c71a4ea6b666278168"),
        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", exact: "0.65.0")
    ],
    targets: [
        .executableTarget(
            name: "PictureJigsawProof",
            dependencies: [.product(name: "PuzzleMechanics", package: "puzzlecore"),
                           .product(name: "JavaScriptKit", package: "JavaScriptKit")],
            swiftSettings: [.enableExperimentalFeature("Extern"), .swiftLanguageMode(.v5)],
            plugins: [.plugin(name: "BridgeJS", package: "JavaScriptKit")]
        )
    ]
)
