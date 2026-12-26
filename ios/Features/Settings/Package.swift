// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SettingsFeature",
    defaultLocalization: "en",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "SettingsFeature", targets: ["SettingsFeature"]),
    ],
    dependencies: [
        .package(path: "../../Packages/HydraKit"),
        .package(path: "../../Packages/HydraDesign"),
    ],
    targets: [
        .target(
            name: "SettingsFeature",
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
