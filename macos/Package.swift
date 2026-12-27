// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FDBApp",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "FDBApp", path: "Sources/FDBApp"),
        .testTarget(name: "FDBAppTests", dependencies: ["FDBApp"], path: "Tests/FDBAppTests")
    ]
)
