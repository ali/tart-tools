import XCTest
import SwiftMCP
@testable import TartMCP

final class ResponseTests: XCTestCase {
    func testMCPResponseSuccess() throws {
        let response = MCPResponse.success(["key": "value"])
        XCTAssertTrue(response.ok)
        XCTAssertNotNil(response.data)
        XCTAssertNil(response.error)
    }

    func testMCPResponseFailure() throws {
        let response = MCPResponse<String>.failure(TartError.vmNotFound.mcpError)
        XCTAssertFalse(response.ok)
        XCTAssertNil(response.data)
        XCTAssertNotNil(response.error)
        XCTAssertEqual(response.error?.code, "VM_NOT_FOUND")
    }

    func testJSONRPCRequestParsing() throws {
        let json = """
        {"jsonrpc":"2.0","id":1,"method":"ping","params":{}}
        """
        let data = json.data(using: .utf8)!
        let request = try JSONDecoder().decode(JSONRPCRequest.self, from: data)

        XCTAssertEqual(request.jsonrpc, "2.0")
        XCTAssertEqual(request.method, "ping")
        if case .int(let id) = request.id {
            XCTAssertEqual(id, 1)
        } else {
            XCTFail("Expected int ID, got \(String(describing: request.id))")
        }
    }

    func testJSONRPCRequestWithStringID() throws {
        let json = """
        {"jsonrpc":"2.0","id":"abc-123","method":"test"}
        """
        let data = json.data(using: .utf8)!
        let request = try JSONDecoder().decode(JSONRPCRequest.self, from: data)

        if case .string(let id) = request.id {
            XCTAssertEqual(id, "abc-123")
        } else {
            XCTFail("Expected string ID")
        }
    }

    func testAnyCodableRoundTrip() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        // Test string
        let stringValue = AnyCodable("hello")
        let stringData = try encoder.encode(stringValue)
        let decodedString = try decoder.decode(AnyCodable.self, from: stringData)
        XCTAssertEqual(decodedString.string(), "hello")

        // Test int
        let intValue = AnyCodable(42)
        let intData = try encoder.encode(intValue)
        let decodedInt = try decoder.decode(AnyCodable.self, from: intData)
        XCTAssertEqual(decodedInt.int(), 42)

        // Test bool
        let boolValue = AnyCodable(true)
        let boolData = try encoder.encode(boolValue)
        let decodedBool = try decoder.decode(AnyCodable.self, from: boolData)
        XCTAssertEqual(decodedBool.bool(), true)
    }
}
