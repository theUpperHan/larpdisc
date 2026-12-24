// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LarpDisc",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "LarpDisc", path: "Sources/LarpDisc")]
)
