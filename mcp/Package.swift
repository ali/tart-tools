// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TartMCP",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "tart-mcp", targets: ["TartMCP"]),
        .library(name: "SwiftMCP", targets: ["SwiftMCP"])
    ],
    targets: [
        // Generic MCP server library
        .target(
            name: "SwiftMCP",
            path: "Sources/SwiftMCP"
        ),
        // Tart-specific MCP server executable
        .executableTarget(
            name: "TartMCP",
            dependencies: ["SwiftMCP"],
            path: "Sources/TartMCP"
        ),
        // Tests
        .testTarget(
            name: "SwiftMCPTests",
            dependencies: ["SwiftMCP"],
            path: "Tests/SwiftMCPTests"
        ),
        .testTarget(
            name: "TartMCPTests",
            dependencies: ["TartMCP"],
            path: "Tests/TartMCPTests"
        )
    ]
)
