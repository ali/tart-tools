// swift-tools-version: 6.0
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
            path: "Sources/SwiftMCP",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // Tart-specific MCP server executable
        .executableTarget(
            name: "TartMCP",
            dependencies: ["SwiftMCP"],
            path: "Sources/TartMCP",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // Tests
        .testTarget(
            name: "SwiftMCPTests",
            dependencies: ["SwiftMCP"],
            path: "Tests/SwiftMCPTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "TartMCPTests",
            dependencies: ["TartMCP"],
            path: "Tests/TartMCPTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
