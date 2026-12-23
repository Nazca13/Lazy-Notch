// swift-tools-version: 5.7

import PackageDescription

let package = Package(
    name: "LazyNotch",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .executable(name: "LazyNotch", targets: ["LazyNotch"])
    ],
    targets: [
        .executableTarget(
            name: "LazyNotch",
            path: "Sources/LazyNotch"
        ),
        .testTarget(
            name: "LazyNotchTests",
            dependencies: ["LazyNotch"],
            path: "Tests/LazyNotchTests"
        )
    ]
)
