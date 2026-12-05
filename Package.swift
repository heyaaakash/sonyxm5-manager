// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SonyXM5Manager",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "SonyXM5Manager", path: "Sources", linkerSettings: [
            .linkedFramework("IOBluetooth"), .linkedFramework("AppKit"), .linkedFramework("SwiftUI")
        ]),
        .testTarget(name: "SonyXM5ManagerTests", dependencies: ["SonyXM5Manager"], path: "Tests")
    ]
)
