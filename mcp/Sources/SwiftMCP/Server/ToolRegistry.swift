import Foundation

/// Registry of available MCP tools
/// Thread-safe: uses lock for concurrent access
public final class ToolRegistry: @unchecked Sendable {
    public typealias ToolHandler = @Sendable ([String: AnyCodable]?) async throws -> ToolResult

    private var tools: [String: ToolDefinition] = [:]
    private var handlers: [String: ToolHandler] = [:]
    private let lock = NSLock()

    public init() {}

    /// Register a tool with its handler
    public func register(_ tool: ToolDefinition, handler: @escaping ToolHandler) {
        lock.lock()
        defer { lock.unlock() }
        tools[tool.name] = tool
        handlers[tool.name] = handler
    }

    /// Get all registered tool definitions
    public func listTools() -> [ToolDefinition] {
        lock.lock()
        defer { lock.unlock() }
        return Array(tools.values).sorted { $0.name < $1.name }
    }

    /// Check if a tool exists
    public func hasMethod(_ name: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return handlers[name] != nil
    }

    /// Dispatch a tool call
    public func dispatch(_ method: String, params: [String: AnyCodable]?) async throws -> ToolResult {
        let handler: ToolHandler? = {
            lock.lock()
            defer { lock.unlock() }
            return handlers[method]
        }()
        guard let handler else {
            return .failure(MCPError.custom(code: "METHOD_NOT_FOUND", message: "Unknown method: \(method)"))
        }
        return try await handler(params)
    }
}
