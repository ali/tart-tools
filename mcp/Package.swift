// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TartMCP",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "tart-mcp", targets: ["TartMCP"])
    ],
    targets: [
        .executableTarget(
            name: "TartMCP",
            path: "Sources/TartMCP"
        ),
        .testTarget(
            name: "TartMCPTests",
            dependencies: ["TartMCP"],
            path: "Tests/TartMCPTests"
        )
    ]
)
