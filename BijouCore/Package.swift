// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "BijouCore",
    platforms: [.iOS("17.4"), .tvOS("17.4"), .macOS(.v14)],
    products: [
        .library(name: "BijouCore", targets: ["BijouCore"])
    ],
    targets: [
        .target(name: "BijouCore"),
        .testTarget(name: "BijouCoreTests", dependencies: ["BijouCore"]),
    ]
)
