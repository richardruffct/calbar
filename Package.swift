// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "CalBar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "CalBar", path: "Sources/CalBar")
    ]
)
