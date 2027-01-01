// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "bijou",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../BijouCore")
    ],
    targets: [
        .executableTarget(name: "bijou", dependencies: ["BijouCore"])
    ]
)
