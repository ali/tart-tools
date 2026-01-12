import XCTest
@testable import SwiftMCP

final class ServerTests: XCTestCase {

    func testToolRegistration() async {
        let registry = ToolRegistry()

        await registry.register(
            ToolDefinition(
                name: "ping",
                description: "Test connectivity",
                inputSchema: .empty
            )
        ) { _ in
            .success(["pong": true])
        }

        let hasMethod = await registry.hasMethod("ping")
        let hasNonexistent = await registry.hasMethod("nonexistent")
        let toolCount = await registry.listTools().count

        XCTAssertTrue(hasMethod)
        XCTAssertFalse(hasNonexistent)
        XCTAssertEqual(toolCount, 1)
    }

    func testToolDispatch() async throws {
        let registry = ToolRegistry()

        await registry.register(
            ToolDefinition(
                name: "echo",
                description: "Echo message",
                inputSchema: ToolDefinition.InputSchema(
                    properties: ["message": .init(type: "string", description: "Message to echo")],
                    required: ["message"]
                )
            )
        ) { params in
            let message = params?["message"]?.string() ?? "empty"
            return .success(["echoed": message])
        }

        let result = try await registry.dispatch("echo", params: ["message": AnyCodable("hello")])

        if case .success = result {
            // Success
        } else {
            XCTFail("Expected success result")
        }
    }

    func testUnknownMethodDispatch() async throws {
        let registry = ToolRegistry()

        let result = try await registry.dispatch("nonexistent", params: nil)

        if case .failure(let error) = result {
            XCTAssertEqual(error.code, "METHOD_NOT_FOUND")
        } else {
            XCTFail("Expected failure result")
        }
    }

    func testMCPServerCreation() async {
        let server = MCPServer(name: "test-server", version: "1.0.0")

        await server.registerTool(
            name: "ping",
            description: "Test connectivity"
        ) { _ in
            .success(["pong": true])
        }

        let hasMethod = await server.registry.hasMethod("ping")
        XCTAssertTrue(hasMethod)
    }
}
