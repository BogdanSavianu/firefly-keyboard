// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "iikb",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [.library(name: "KeyboardCore", targets: ["KeyboardCore"]), .library(name: "KeyboardEnglish", targets: ["KeyboardEnglish"])],
    targets: [
        .target(name: "KeyboardCore"),
        .target(
            name: "KeyboardEnglish", dependencies: ["KeyboardCore"], exclude: ["Resources/LEXICON-LICENSE"],
            resources: [
                .copy("Resources/en.lexicon"), .copy("Resources/emoji.txt"), .copy("Resources/emoji-search.txt"),
            ]),
        // Only the tests themselves: what they test is built as it ships.
        .testTarget(
            name: "KeyboardCoreTests", dependencies: ["KeyboardCore"], exclude: ["Languages"],
            swiftSettings: [.unsafeFlags(["-Onone", "-no-whole-module-optimization"])]),
    ])
