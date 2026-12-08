// swift-tools-version: 6.0
import PackageDescription

// Core targets are Foundation-only and build on Linux, so `swift test` gives a fast loop there.
// UI targets need SwiftUI/UIKit and are only declared on Apple platforms.

var products: [Product] = [
    .library(name: "FoyerCore", targets: ["FoyerCore"]),
    .library(name: "ArrCore", targets: ["ArrCore"]),
    .library(name: "SonarrCore", targets: ["SonarrCore"]),
    .library(name: "RadarrCore", targets: ["RadarrCore"]),
]

var targets: [Target] = [
    .target(name: "FoyerCore"),
    .target(name: "ArrCore", dependencies: ["FoyerCore"]),
    .target(name: "SonarrCore", dependencies: ["ArrCore"]),
    .target(name: "RadarrCore", dependencies: ["ArrCore"]),
    .testTarget(name: "FoyerCoreTests", dependencies: ["FoyerCore"]),
]

#if !os(Linux)
products += [
    .library(name: "FoyerUI", targets: ["FoyerUI"]),
    .library(name: "ArrUI", targets: ["ArrUI"]),
    .library(name: "SonarrUI", targets: ["SonarrUI"]),
    .library(name: "RadarrUI", targets: ["RadarrUI"]),
]
targets += [
    .target(name: "FoyerUI", dependencies: ["FoyerCore"]),
    .target(name: "ArrUI", dependencies: ["FoyerUI", "ArrCore"]),
    .target(name: "SonarrUI", dependencies: ["SonarrCore", "ArrUI"]),
    .target(name: "RadarrUI", dependencies: ["RadarrCore", "ArrUI"]),
]
#endif

let package = Package(
    name: "FoyerKit",
    platforms: [.iOS("27.0")],
    products: products,
    targets: targets,
    swiftLanguageModes: [.v6]
)
