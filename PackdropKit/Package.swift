// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PackdropKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "PackdropKit", targets: ["PackdropKit"]),
        .executable(name: "packdrop", targets: ["packdrop"]),
    ],
    targets: [
        .target(name: "PackdropKit"),
        .executableTarget(name: "packdrop", dependencies: ["PackdropKit"]),
        .testTarget(name: "PackdropKitTests", dependencies: ["PackdropKit"]),
    ]
)
