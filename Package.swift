// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "EBikeDash",
    platforms: [.iOS(.v16)],
    targets: [
        .executableTarget(name: "EBikeDash", path: "Sources/EBikeDash")
    ]
)
