import Foundation

/// Definition of an MCP tool
struct ToolDefinition: Encodable {
    let name: String
    let description: String
    let inputSchema: InputSchema

    struct InputSchema: Encodable {
        let type: String = "object"
        let properties: [String: PropertySchema]
        let required: [String]
    }

    struct PropertySchema: Encodable {
        let type: String
        let description: String
        let `enum`: [String]?
        let `default`: AnyCodable?

        init(type: String, description: String, enum enumValues: [String]? = nil, default defaultValue: (some Encodable)? = nil as String?) {
            self.type = type
            self.description = description
            self.enum = enumValues
            self.default = defaultValue.map { AnyCodable($0) }
        }
    }
}

/// Result type for tool execution
enum ToolResult {
    case success(any Encodable)
    case failure(MCPError)

    var response: MCPResponse<AnyCodable> {
        switch self {
        case .success(let data):
            return MCPResponse(ok: true, data: AnyCodable(data), error: nil)
        case .failure(let error):
            return MCPResponse(ok: false, data: nil, error: error)
        }
    }
}

/// Registry of available MCP tools
final class ToolRegistry {
    typealias ToolHandler = ([String: AnyCodable]?) async throws -> ToolResult

    private var tools: [String: ToolDefinition] = [:]
    private var handlers: [String: ToolHandler] = [:]

    /// Register a tool with its handler
    func register(_ tool: ToolDefinition, handler: @escaping ToolHandler) {
        tools[tool.name] = tool
        handlers[tool.name] = handler
    }

    /// Get all registered tool definitions
    func listTools() -> [ToolDefinition] {
        Array(tools.values).sorted { $0.name < $1.name }
    }

    /// Check if a tool exists
    func hasMethod(_ name: String) -> Bool {
        handlers[name] != nil
    }

    /// Dispatch a tool call
    func dispatch(_ method: String, params: [String: AnyCodable]?) async throws -> ToolResult {
        guard let handler = handlers[method] else {
            return .failure(MCPError.custom(code: "METHOD_NOT_FOUND", message: "Unknown method: \(method)"))
        }
        return try await handler(params)
    }
}
