// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RecompilationsFeature",
    defaultLocalization: "en",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "RecompilationsFeature", targets: ["RecompilationsFeature"]),
    ],
    dependencies: [
        .package(path: "../../Packages/HydraKit"),
        .package(path: "../../Packages/HydraDesign"),
    ],
    targets: [
        .target(
            name: "RecompilationsFeature",
            dependencies: [
                .product(name: "HydraModel", package: "HydraKit"),
                .product(name: "HydraData", package: "HydraKit"),
                .product(name: "HydraDesign", package: "HydraDesign"),
                .product(name: "HydraUI", package: "HydraDesign"),
            ],
            resources: [.process("Resources")]
        ),
    ]
)
