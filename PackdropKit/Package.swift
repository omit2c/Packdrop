// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PackdropKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "PackdropKit", targets: ["PackdropKit"]),
        .executable(name: "packdrop", targets: ["PackdropTool"]),
    ],
    targets: [
        .target(name: "PackdropKit"),
        // Not called "packdrop", because a disk that ignores case would mix it up with the app's own module.
        .executableTarget(name: "PackdropTool", dependencies: ["PackdropKit"], path: "Sources/packdrop"),
        .testTarget(name: "PackdropKitTests", dependencies: ["PackdropKit"]),
    ]
)
