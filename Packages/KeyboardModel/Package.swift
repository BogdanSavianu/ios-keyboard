// swift-tools-version: 6.2
import PackageDescription

/// Everything the keyboard does that needs no screen: layouts, touches, light, settings. Tested on the Mac.
let package = Package(
    name: "KeyboardModel",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [.library(name: "KeyboardModel", targets: ["KeyboardModel"])],
    dependencies: [.package(path: "../../Vendor/iikb")],
    targets: [
        .target(name: "KeyboardModel", dependencies: [.product(name: "KeyboardCore", package: "iikb")]),
        .testTarget(name: "KeyboardModelTests", dependencies: ["KeyboardModel"]),
    ])
