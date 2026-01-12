import XCTest
import SwiftMCP
@testable import TartMCP

/// Integration tests for the MCP server
final class IntegrationTests: XCTestCase {

    // MARK: - Tool Registration

    func testAllToolsRegistered() async {
        let tartServer = await TartMCPServer.create()
        let tools = await tartServer.server.registry.listTools()

        // Verify expected tool count (22 as of this implementation)
        XCTAssertGreaterThanOrEqual(tools.count, 22, "Expected at least 22 tools registered")

        // Verify core tools exist
        let toolNames = Set(tools.map { $0.name })

        // Ping
        XCTAssertTrue(toolNames.contains("ping"))

        // Lifecycle
        XCTAssertTrue(toolNames.contains("tart_clone"))
        XCTAssertTrue(toolNames.contains("tart_run"))
        XCTAssertTrue(toolNames.contains("tart_stop"))
        XCTAssertTrue(toolNames.contains("tart_delete"))

        // Info
        XCTAssertTrue(toolNames.contains("tart_list"))
        XCTAssertTrue(toolNames.contains("tart_get"))
        XCTAssertTrue(toolNames.contains("tart_set"))
        XCTAssertTrue(toolNames.contains("tart_ip"))

        // Guest agent
        XCTAssertTrue(toolNames.contains("tart_wait_ready"))
        XCTAssertTrue(toolNames.contains("tart_exec"))
        XCTAssertTrue(toolNames.contains("tart_exec_script"))
        XCTAssertTrue(toolNames.contains("tart_screenshot"))
        XCTAssertTrue(toolNames.contains("tart_read_file"))
        XCTAssertTrue(toolNames.contains("tart_write_file"))

        // SSH fallback
        XCTAssertTrue(toolNames.contains("tart_ssh"))
        XCTAssertTrue(toolNames.contains("tart_ssh_setup"))
        XCTAssertTrue(toolNames.contains("tart_scp_upload"))
        XCTAssertTrue(toolNames.contains("tart_scp_download"))
        XCTAssertTrue(toolNames.contains("tart_ssh_tunnel"))

        // Convenience
        XCTAssertTrue(toolNames.contains("tart_workspace"))
        XCTAssertTrue(toolNames.contains("tart_cleanup"))
    }

    func testToolDefinitionsHaveDescriptions() async {
        let tartServer = await TartMCPServer.create()
        let tools = await tartServer.server.registry.listTools()

        for tool in tools {
            XCTAssertFalse(tool.description.isEmpty, "Tool \(tool.name) should have a description")
        }
    }

    func testToolDefinitionsHaveValidInputSchemas() async {
        let tartServer = await TartMCPServer.create()
        let tools = await tartServer.server.registry.listTools()

        for tool in tools {
            XCTAssertEqual(tool.inputSchema.type, "object", "Tool \(tool.name) should have object input schema")
        }
    }

    // MARK: - Ping Tool

    func testPingToolReturnsSuccess() async throws {
        let tartServer = await TartMCPServer.create()

        let result = try await tartServer.server.registry.dispatch("ping", params: nil as [String: AnyCodable]?)

        if case .success = result {
            // Success
        } else {
            XCTFail("Ping should return success")
        }
    }

    // MARK: - Method Not Found

    func testUnknownMethodReturnsError() async throws {
        let tartServer = await TartMCPServer.create()

        let result = try await tartServer.server.registry.dispatch("nonexistent_method", params: nil as [String: AnyCodable]?)

        if case .failure(let error) = result {
            XCTAssertEqual(error.code, "METHOD_NOT_FOUND")
        } else {
            XCTFail("Unknown method should return error")
        }
    }

    // MARK: - Parameter Validation

    func testCloneRequiresParameters() async throws {
        let tartServer = await TartMCPServer.create()

        // Missing both source and name
        let result1 = try await tartServer.server.registry.dispatch("tart_clone", params: nil as [String: AnyCodable]?)
        if case .failure(let error) = result1 {
            XCTAssertEqual(error.code, "INVALID_PARAMETER")
        } else {
            XCTFail("Clone without params should fail")
        }

        // Missing name
        let result2 = try await tartServer.server.registry.dispatch("tart_clone", params: ["source": AnyCodable("test")])
        if case .failure(let error) = result2 {
            XCTAssertEqual(error.code, "INVALID_PARAMETER")
        } else {
            XCTFail("Clone without name should fail")
        }
    }

    func testExecRequiresParameters() async throws {
        let tartServer = await TartMCPServer.create()

        // Missing command
        let result = try await tartServer.server.registry.dispatch("tart_exec", params: ["name": AnyCodable("test")])
        if case .failure(let error) = result {
            XCTAssertEqual(error.code, "INVALID_PARAMETER")
        } else {
            XCTFail("Exec without command should fail")
        }
    }

    // MARK: - State Store Integration

    func testStateStoreIntegration() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = StateStore(directory: tempDir)
        let allocator = NameAllocator(store: store, prefix: "test")

        // Allocate a name
        let name1 = try allocator.allocate(hint: "myvm")
        XCTAssertEqual(name1, "test-myvm")

        // Create a record with that name
        let record = VMRecord(name: name1, source: "test-image", status: .ready)
        try store.upsert(record)

        // Allocating same hint should give different name
        let name2 = try allocator.allocate(hint: "myvm")
        XCTAssertNotEqual(name1, name2)
        XCTAssertTrue(name2.hasPrefix("test-myvm-"))
    }
}

/// Tests for JSON-RPC protocol handling
final class JSONRPCProtocolTests: XCTestCase {

    func testRequestIDParsing() throws {
        // Integer ID
        let json1 = """
        {"jsonrpc":"2.0","id":42,"method":"test"}
        """
        let request1 = try JSONDecoder().decode(JSONRPCRequest.self, from: json1.data(using: .utf8)!)
        if case .int(let id) = request1.id {
            XCTAssertEqual(id, 42)
        } else {
            XCTFail("Expected int ID")
        }

        // String ID
        let json2 = """
        {"jsonrpc":"2.0","id":"req-123","method":"test"}
        """
        let request2 = try JSONDecoder().decode(JSONRPCRequest.self, from: json2.data(using: .utf8)!)
        if case .string(let id) = request2.id {
            XCTAssertEqual(id, "req-123")
        } else {
            XCTFail("Expected string ID")
        }

        // Null ID - decodes as nil (Optional.none) since id is now optional
        let json3 = """
        {"jsonrpc":"2.0","id":null,"method":"test"}
        """
        let request3 = try JSONDecoder().decode(JSONRPCRequest.self, from: json3.data(using: .utf8)!)
        // With optional id, null decodes as nil
        XCTAssertNil(request3.id)
    }

    func testResponseEncoding() throws {
        let response = JSONRPCResponse.success(id: .int(1), result: ["key": "value"])

        let data = try JSONEncoder().encode(response)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(json["jsonrpc"] as? String, "2.0")
        XCTAssertEqual(json["id"] as? Int, 1)
        XCTAssertNotNil(json["result"])
    }

    func testErrorResponseEncoding() throws {
        let response = JSONRPCResponse.error(id: .string("test"), code: -32600, message: "Invalid Request")

        let data = try JSONEncoder().encode(response)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(json["jsonrpc"] as? String, "2.0")
        XCTAssertEqual(json["id"] as? String, "test")

        let error = json["error"] as! [String: Any]
        XCTAssertEqual(error["code"] as? Int, -32600)
        XCTAssertEqual(error["message"] as? String, "Invalid Request")
    }
}
