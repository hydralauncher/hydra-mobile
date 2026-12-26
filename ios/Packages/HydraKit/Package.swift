// swift-tools-version: 6.2
import PackageDescription

// UI-free core: domain models, the API client and the data layer. Builds for macOS too, so
// `swift build` checks it on the host without a simulator.
let package = Package(
    name: "HydraKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "HydraShared", targets: ["HydraShared"]),
        .library(name: "HydraModel", targets: ["HydraModel"]),
        .library(name: "HydraNetwork", targets: ["HydraNetwork"]),
        .library(name: "HydraData", targets: ["HydraData"]),
    ],
    targets: [
        .target(name: "HydraShared"),
        .target(name: "HydraModel", resources: [.process("Resources")]),
        .target(name: "HydraNetwork", dependencies: ["HydraShared"]),
        .target(name: "HydraData", dependencies: ["HydraModel", "HydraNetwork", "HydraShared"]),
    ]
)
