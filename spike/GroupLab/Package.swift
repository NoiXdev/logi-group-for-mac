// swift-tools-version:5.9
// WEGWERF-PROTOTYP (Spike): Testwerkzeug für Logitech Group auf macOS.
import PackageDescription

let package = Package(
    name: "GroupLab",
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(name: "CLibUSB", path: "Sources/CLibUSB"),
        .executableTarget(
            name: "GroupLab",
            dependencies: ["CLibUSB"],
            linkerSettings: [.unsafeFlags(["-L/opt/homebrew/lib"])]
        ),
    ]
)
