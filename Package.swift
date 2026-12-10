// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LogiGroupForMac",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "LogiGroupForMac", targets: ["LogiGroupForMac"])],
    targets: [
        .target(name: "LogiGroupCore"),
        .target(name: "CUSBControl", linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreFoundation")]),
        .executableTarget(name: "LogiGroupForMac", dependencies: ["LogiGroupCore", "CUSBControl"]),
        .testTarget(name: "LogiGroupCoreTests", dependencies: ["LogiGroupCore"]),
    ]
)
