// swift-tools-version: 6.2
import PackageDescription

/// The keyboard as it is seen and touched. It decides nothing: touches go to `Board`, and what comes out is drawn.
let package = Package(
    name: "KeyboardViews",
    platforms: [.iOS(.v26)],
    products: [.library(name: "KeyboardViews", targets: ["KeyboardViews"])],
    dependencies: [.package(path: "../KeyboardModel"), .package(path: "../../Vendor/iikb")],
    targets: [
        .target(
            name: "KeyboardViews",
            dependencies: [
                "KeyboardModel", .product(name: "KeyboardCore", package: "iikb"),
                .product(name: "KeyboardWords", package: "KeyboardModel"),
            ],
            resources: [.copy("Artisans")],
            swiftSettings: [.defaultIsolation(MainActor.self)])
    ])
