// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SilkySmoothSilicon",
    platforms: [.macOS(.v14)],
    targets: [
        // Parsing and system readings, with no user interface.
        .target(name: "SilkyCore"),
        .executableTarget(name: "SilkySmoothSilicon", dependencies: ["SilkyCore"]),
        // Tests as a plain program, because XCTest needs the full Xcode.
        .executableTarget(name: "SilkyChecks", dependencies: ["SilkyCore"])
    ]
)
