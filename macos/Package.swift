// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "FDBApp",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Test-only: view inspection for UI tests. Never linked into the app.
        .package(url: "https://github.com/nalexn/ViewInspector.git", from: "0.10.0")
    ],
    targets: [
        .executableTarget(name: "FDBApp", path: "Sources/FDBApp"),
        .testTarget(name: "FDBAppTests", dependencies: ["FDBApp", .product(name: "ViewInspector", package: "ViewInspector")], path: "Tests/FDBAppTests")
    ]
)
