// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "bijou",
    platforms: [.macOS("14.4")],
    dependencies: [
        .package(path: "../BijouCore")
    ],
    targets: [
        .executableTarget(name: "bijou", dependencies: ["BijouCore"])
    ]
)
