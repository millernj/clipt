// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClipCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "ClipCore", targets: ["ClipCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
    ],
    targets: [
        .target(
            name: "ClipCore",
            dependencies: [.product(name: "GRDB", package: "GRDB.swift")]
        ),
        .testTarget(
            name: "ClipCoreTests",
            dependencies: ["ClipCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
