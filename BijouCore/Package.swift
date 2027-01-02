// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "BijouCore",
    platforms: [.iOS("17.4"), .tvOS("17.4"), .macOS("14.4")],
    products: [
        .library(name: "BijouCore", targets: ["BijouCore"])
    ],
    dependencies: [
        .package(path: "../BijouPlayer")
    ],
    targets: [
        .target(name: "BijouCore", dependencies: [.product(name: "PlayerRules", package: "BijouPlayer")]),
        .testTarget(name: "BijouCoreTests", dependencies: ["BijouCore"]),
    ]
)
