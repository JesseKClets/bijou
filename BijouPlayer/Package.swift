// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "BijouPlayer",
    platforms: [.iOS("17.4"), .tvOS("17.4"), .macOS("14.4")],
    products: [
        // Decides, without Apple's frameworks.
        .library(name: "PlayerRules", targets: ["PlayerRules"])
    ],
    targets: [
        .target(name: "PlayerRules"),
        .testTarget(name: "PlayerRulesTests", dependencies: ["PlayerRules"]),
    ]
)

// The player itself needs Apple's frameworks, and Linux only runs the tests of the rules.
#if !os(Linux)
    package.products.append(.library(name: "BijouPlayer", targets: ["BijouPlayer"]))
    // Its own dependencies are pinned in Package.resolved of the app.
    package.dependencies.append(.package(url: "https://github.com/superuser404notfound/AetherEngine", exact: "8.1.0"))
    package.targets.append(
        .target(
            name: "BijouPlayer",
            dependencies: ["PlayerRules", .product(name: "AetherEngine", package: "AetherEngine")]))
#endif
