// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AsaCore",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "AsaCore", targets: ["AsaCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.0.0"),
    ],
    targets: [
        .target(
            name: "AsaCore",
            dependencies: [.product(name: "GRDB", package: "GRDB.swift")]
        ),
        .testTarget(name: "AsaCoreTests", dependencies: ["AsaCore"]),
    ],
    swiftLanguageModes: [.v6]
)
