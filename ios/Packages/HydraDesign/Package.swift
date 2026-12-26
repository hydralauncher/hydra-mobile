// swift-tools-version: 6.2
import PackageDescription

// iOS-only UI foundation: Hydra's tokens and Liquid Glass components (HydraDesign), and the
// app-wide UI contract every feature shares: routes, tabs, account access (HydraUI).
let package = Package(
    name: "HydraDesign",
    defaultLocalization: "en",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "HydraDesign", targets: ["HydraDesign"]),
        .library(name: "HydraUI", targets: ["HydraUI"]),
    ],
    dependencies: [
        .package(path: "../HydraKit"),
    ],
    targets: [
        .target(
            name: "HydraDesign",
            dependencies: [.product(name: "HydraShared", package: "HydraKit")],
            resources: [.process("Resources")]
        ),
        .target(
            name: "HydraUI",
            dependencies: [
                "HydraDesign",
                .product(name: "HydraShared", package: "HydraKit"),
                .product(name: "HydraModel", package: "HydraKit"),
                .product(name: "HydraData", package: "HydraKit"),
            ],
            resources: [.process("Resources")]
        ),
    ]
)
