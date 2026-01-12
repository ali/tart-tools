import Foundation

/// Standard MCP response envelope
public struct MCPResponse<T: Encodable>: Encodable {
    public let ok: Bool
    public let data: T?
    public let error: MCPError?

    public init(ok: Bool, data: T?, error: MCPError?) {
        self.ok = ok
        self.data = data
        self.error = error
    }

    public static func success(_ data: T) -> MCPResponse {
        MCPResponse(ok: true, data: data, error: nil)
    }

    public static func failure(_ error: MCPError) -> MCPResponse<T> {
        MCPResponse(ok: false, data: nil, error: error)
    }
}

/// MCP error structure (generic errors only)
public struct MCPError: Codable, Sendable {
    public let code: String
    public let message: String

    public init(code: String, message: String) {
        self.code = code
        self.message = message
    }

    // Generic MCP errors
    public static let invalidParameter = MCPError(code: "INVALID_PARAMETER", message: "Invalid parameter")
    public static let methodNotFound = MCPError(code: "METHOD_NOT_FOUND", message: "Method not found")
    public static let internalError = MCPError(code: "INTERNAL_ERROR", message: "Internal error")
    public static let timeout = MCPError(code: "TIMEOUT", message: "Operation timed out")

    /// Create custom error with specific code and message
    public static func custom(code: String, message: String) -> MCPError {
        MCPError(code: code, message: message)
    }
}

/// Definition of an MCP tool
public struct ToolDefinition: Encodable, Sendable {
    public let name: String
    public let description: String
    public let inputSchema: InputSchema

    public init(name: String, description: String, inputSchema: InputSchema) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
    }

    public struct InputSchema: Encodable, Sendable {
        public let type: String = "object"
        public let properties: [String: PropertySchema]
        public let required: [String]

        public init(properties: [String: PropertySchema], required: [String]) {
            self.properties = properties
            self.required = required
        }

        public static var empty: InputSchema {
            InputSchema(properties: [:], required: [])
        }
    }

    public struct PropertySchema: Encodable, Sendable {
        public let type: String
        public let description: String
        public let `enum`: [String]?
        public let `default`: AnyCodable?

        public init(type: String, description: String, enum enumValues: [String]? = nil, default defaultValue: (some Encodable)? = nil as String?) {
            self.type = type
            self.description = description
            self.enum = enumValues
            self.default = defaultValue.map { AnyCodable($0) }
        }
    }
}

/// Result type for tool execution
/// Note: Marked @unchecked Sendable because while `any Encodable` isn't inherently Sendable,
/// in practice all tool handlers return Sendable types (structs with Codable properties).
/// The existential is needed for ergonomic handler return types.
public enum ToolResult: @unchecked Sendable {
    case success(any Encodable)
    case failure(MCPError)

    public var response: MCPResponse<AnyCodable> {
        switch self {
            case .success(let data):
                return MCPResponse(ok: true, data: AnyCodable(data), error: nil)
            case .failure(let error):
                return MCPResponse(ok: false, data: nil, error: error)
        }
    }
}
