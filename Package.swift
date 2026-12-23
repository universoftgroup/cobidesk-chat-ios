// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "CobideskChat",
    platforms: [.iOS(.v13)],
    products: [
        .library(name: "CobideskChat", targets: ["CobideskChat"]),
    ],
    targets: [
        .target(name: "CobideskChat", path: "Sources/CobideskChat"),
        .testTarget(name: "CobideskChatTests", dependencies: ["CobideskChat"], path: "Tests/CobideskChatTests"),
    ]
)
