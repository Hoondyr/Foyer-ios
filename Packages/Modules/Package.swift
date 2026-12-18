// swift-tools-version: 6.0
import PackageDescription

// Core targets are Foundation-only and build on Linux, so `swift test` gives a fast loop there.
// UI targets need SwiftUI/UIKit and are only declared on Apple platforms.

var products: [Product] = [
    .library(name: "Core", targets: ["Core"]),
    .library(name: "LibraryManagerCore", targets: ["LibraryManagerCore"]),
    .library(name: "SonarrCore", targets: ["SonarrCore"]),
    .library(name: "RadarrCore", targets: ["RadarrCore"]),
    .library(name: "LidarrCore", targets: ["LidarrCore"]),
    .library(name: "BazarrCore", targets: ["BazarrCore"]),
    .library(name: "BeszelCore", targets: ["BeszelCore"]),
    .library(name: "PortainerCore", targets: ["PortainerCore"]),
    .library(name: "SSHCore", targets: ["SSHCore"]),
]

var targets: [Target] = [
    .target(name: "Core"),
    .target(name: "LibraryManagerCore", dependencies: ["Core"]),
    .target(name: "SonarrCore", dependencies: ["LibraryManagerCore"]),
    .target(name: "RadarrCore", dependencies: ["LibraryManagerCore"]),
    .target(name: "LidarrCore", dependencies: ["LibraryManagerCore"]),
    .target(name: "BazarrCore", dependencies: ["Core"]),
    .target(name: "BeszelCore", dependencies: ["Core"]),
    .target(name: "PortainerCore", dependencies: ["Core"]),
    .target(name: "SSHCore", dependencies: ["Core"]),
    // Shared test helpers (URL stubbing, fixtures). Not a product; only test targets use it.
    .target(name: "TestSupport", path: "Tests/TestSupport"),
    .testTarget(name: "CoreTests", dependencies: ["Core", "TestSupport"]),
    .testTarget(name: "LibraryManagerCoreTests", dependencies: ["LibraryManagerCore", "Core", "TestSupport"], resources: [.copy("Fixtures")]),
    .testTarget(name: "SonarrCoreTests", dependencies: ["SonarrCore", "TestSupport"], resources: [.copy("Fixtures")]),
    .testTarget(name: "RadarrCoreTests", dependencies: ["RadarrCore", "TestSupport"], resources: [.copy("Fixtures")]),
    .testTarget(name: "LidarrCoreTests", dependencies: ["LidarrCore", "TestSupport"], resources: [.copy("Fixtures")]),
    .testTarget(name: "BazarrCoreTests", dependencies: ["BazarrCore", "TestSupport"], resources: [.copy("Fixtures")]),
    .testTarget(name: "BeszelCoreTests", dependencies: ["BeszelCore", "TestSupport"], resources: [.copy("Fixtures")]),
    .testTarget(name: "PortainerCoreTests", dependencies: ["PortainerCore", "TestSupport"], resources: [.copy("Fixtures")]),
    .testTarget(name: "SSHCoreTests", dependencies: ["SSHCore", "Core"]),
]

var dependencies: [Package.Dependency] = []

#if !os(Linux)
// The SSH library and the terminal screen (the person, 2026-12-11 and 2026-12-12), pinned
// exactly: updating any of them is the person's call after reading the diff (2026-12-14).
dependencies += [
    .package(url: "https://github.com/orlandos-nl/Citadel.git", exact: "0.12.1"),
    .package(url: "https://github.com/Wellz26/swift-nio-ssh.git", exact: "0.3.8"),
    .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.99.6"),
    // Already in the graph through Citadel (same range); named so SSHUI can import NIOCore's types.
    .package(url: "https://github.com/apple/swift-nio.git", from: "2.81.0"),
]
products += [
    .library(name: "SharedUI", targets: ["SharedUI"]),
    .library(name: "LibraryManagerUI", targets: ["LibraryManagerUI"]),
    .library(name: "SonarrUI", targets: ["SonarrUI"]),
    .library(name: "RadarrUI", targets: ["RadarrUI"]),
    .library(name: "LidarrUI", targets: ["LidarrUI"]),
    .library(name: "BazarrUI", targets: ["BazarrUI"]),
    .library(name: "BeszelUI", targets: ["BeszelUI"]),
    .library(name: "PortainerUI", targets: ["PortainerUI"]),
    .library(name: "SSHUI", targets: ["SSHUI"]),
    .library(name: "TerminalUI", targets: ["TerminalUI"]),
]
targets += [
    .target(name: "SharedUI", dependencies: ["Core"]),
    .target(name: "LibraryManagerUI", dependencies: ["SharedUI", "LibraryManagerCore"]),
    .target(name: "SonarrUI", dependencies: ["SonarrCore", "LibraryManagerUI"]),
    .target(name: "RadarrUI", dependencies: ["RadarrCore", "LibraryManagerUI"]),
    .target(name: "LidarrUI", dependencies: ["LidarrCore", "LibraryManagerUI"]),
    .target(name: "BazarrUI", dependencies: ["BazarrCore", "SharedUI"]),
    .target(name: "BeszelUI", dependencies: ["BeszelCore", "SharedUI"]),
    .target(name: "PortainerUI", dependencies: ["PortainerCore", "SharedUI", "TerminalUI"]),
    // The terminal screen (SwiftTerm), shared by SSH and Portainer's container console.
    .target(name: "TerminalUI", dependencies: ["SSHCore", "SharedUI", .product(name: "SwiftTerm", package: "SwiftTerm")]),
    .target(name: "SSHUI", dependencies: [
        "SSHCore", "SharedUI", "TerminalUI",
        .product(name: "Citadel", package: "Citadel"),
        .product(name: "NIOSSH", package: "swift-nio-ssh"),
        .product(name: "NIOCore", package: "swift-nio"),
    ]),
    .testTarget(name: "SharedUITests", dependencies: ["SharedUI", "TestSupport"]),
]
#endif

let package = Package(
    name: "Modules",
    platforms: [.iOS("27.0")],
    products: products,
    dependencies: dependencies,
    targets: targets,
    swiftLanguageModes: [.v6]
)
