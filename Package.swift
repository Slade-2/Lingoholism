// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "Lingoholism", platforms: [.macOS(.v14), .iOS(.v17)], products: [.library(name: "LingoCore", targets: ["LingoCore"])], targets: [
    .systemLibrary(name: "CSQLite"),
    .target(name: "LingoCore", dependencies: ["CSQLite"]),
    .executableTarget(name: "LingoVisualQA", dependencies: ["LingoCore"], path: "Sources/LingoholismMac", exclude: ["LingoholismApp.swift"], swiftSettings: [.define("LINGO_VISUAL_QA")]),
    .testTarget(name: "LingoCoreTests", dependencies: ["LingoCore"]),
    .testTarget(name: "MacLookupTests", dependencies: ["LingoVisualQA","LingoCore"])
])
