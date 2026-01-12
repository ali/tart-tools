import Foundation

/// Registry of available MCP tools
/// Actor-based: Swift compiler enforces thread safety
public actor ToolRegistry {
    public typealias ToolHandler = @Sendable ([String: AnyCodable]?) async throws -> ToolResult

    private var tools: [String: ToolDefinition] = [:]
    private var handlers: [String: ToolHandler] = [:]

    public init() {}

    /// Register a tool with its handler
    public func register(_ tool: ToolDefinition, handler: @escaping ToolHandler) {
        tools[tool.name] = tool
        handlers[tool.name] = handler
    }

    /// Get all registered tool definitions
    public func listTools() -> [ToolDefinition] {
        return Array(tools.values).sorted { $0.name < $1.name }
    }

    /// Check if a tool exists
    public func hasMethod(_ name: String) -> Bool {
        return handlers[name] != nil
    }

    /// Dispatch a tool call
    public func dispatch(_ method: String, params: [String: AnyCodable]?) async throws -> ToolResult {
        guard let handler = handlers[method] else {
            return .failure(MCPError.custom(code: "METHOD_NOT_FOUND", message: "Unknown method: \(method)"))
        }
        return try await handler(params)
    }
}
