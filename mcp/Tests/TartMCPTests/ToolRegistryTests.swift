import XCTest
import SwiftMCP
@testable import TartMCP

final class ToolRegistryTests: XCTestCase {
    func testRegisterAndListTools() async throws {
        let registry = ToolRegistry()

        // Register a test tool
        await registry.register(
            ToolDefinition(
                name: "test_tool",
                description: "A test tool",
                inputSchema: ToolDefinition.InputSchema(
                    properties: [
                        "name": ToolDefinition.PropertySchema(type: "string", description: "A name parameter")
                    ],
                    required: ["name"]
                )
            )
        ) { params in
            let name = params?["name"]?.string() ?? "unknown"
            return .success(["greeting": "Hello, \(name)!"])
        }

        let tools = await registry.listTools()
        XCTAssertEqual(tools.count, 1)
        XCTAssertEqual(tools[0].name, "test_tool")
    }

    func testDispatchTool() async throws {
        let registry = ToolRegistry()

        await registry.register(
            ToolDefinition(
                name: "echo",
                description: "Echo back the message",
                inputSchema: ToolDefinition.InputSchema(
                    properties: [
                        "message": ToolDefinition.PropertySchema(type: "string", description: "The message to echo")
                    ],
                    required: ["message"]
                )
            )
        ) { params in
            let message = params?["message"]?.string() ?? ""
            return .success(["echo": message])
        }

        let result = try await registry.dispatch("echo", params: ["message": AnyCodable("hello")])

        if case .success(let data) = result {
            // Encode and decode to check the value
            let encoder = JSONEncoder()
            let decoder = JSONDecoder()
            let jsonData = try encoder.encode(AnyCodable(data))
            let decoded = try decoder.decode([String: String].self, from: jsonData)
            XCTAssertEqual(decoded["echo"], "hello")
        } else {
            XCTFail("Expected success result")
        }
    }

    func testDispatchUnknownMethod() async throws {
        let registry = ToolRegistry()

        let result = try await registry.dispatch("unknown", params: nil)

        if case .failure(let error) = result {
            XCTAssertEqual(error.code, "METHOD_NOT_FOUND")
        } else {
            XCTFail("Expected failure result")
        }
    }

    func testHasMethod() async {
        let registry = ToolRegistry()

        await registry.register(
            ToolDefinition(
                name: "exists",
                description: "Test tool",
                inputSchema: .empty
            )
        ) { _ in .success(true) }

        let hasExists = await registry.hasMethod("exists")
        let hasNotExists = await registry.hasMethod("does_not_exist")

        XCTAssertTrue(hasExists)
        XCTAssertFalse(hasNotExists)
    }
}
