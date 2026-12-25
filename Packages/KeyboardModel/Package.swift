// swift-tools-version: 6.2
import PackageDescription

/// Everything the keyboard does that needs no screen: layouts, touches, light, settings. Tested on the Mac.
let package = Package(
    name: "KeyboardModel",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "KeyboardModel", targets: ["KeyboardModel"]), .library(name: "KeyboardWords", targets: ["KeyboardWords"]),
    ],
    dependencies: [.package(path: "../../Vendor/iikb")],
    targets: [
        .target(name: "KeyboardModel", dependencies: [.product(name: "KeyboardCore", package: "iikb")]),
        // The words of both languages, made by Tools/words.
        .target(
            name: "KeyboardWords", dependencies: [.product(name: "KeyboardCore", package: "iikb")],
            resources: [
                .copy("Resources/words.lexicon"), .copy("Resources/words.pairs"), .copy("Resources/emoji.txt"),
                .copy("Resources/WORDS-LICENSE"),
            ]),
        // Types sentences and counts what comes out wrong: Tools/bench
        .executableTarget(name: "TypingBench", dependencies: ["KeyboardModel", "KeyboardWords"]),
        .testTarget(name: "KeyboardModelTests", dependencies: ["KeyboardModel", "KeyboardWords"]),
    ])
