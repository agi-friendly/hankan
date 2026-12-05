// swift-tools-version: 6.0
import PackageDescription

// Shared source/test harness; product app packaging remains in build.sh / Xcode.
let package = Package(
    name: "Hankan",
    platforms: [.macOS(.v15)],
    products: [.library(name: "HankanKit", targets: ["HankanKit"])],
    targets: [
        .target(name: "HankanKit", path: "Sources", exclude: ["main.swift"]),
        .testTarget(name: "HankanTests", dependencies: ["HankanKit"], path: "Tests", resources: [.copy("Fixtures")])
    ],
    swiftLanguageModes: [.v5]
)
