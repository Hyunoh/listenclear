// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ListenCore",
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v14)],
    products: [
        .library(name: "ListenCore", targets: ["ListenCore"])
    ],
    targets: [
        .target(name: "ListenCore"),
        .testTarget(name: "ListenCoreTests", dependencies: ["ListenCore"])
    ]
)
