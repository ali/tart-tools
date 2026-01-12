import Foundation

/// MCP Server that handles JSON-RPC over stdio
/// Note: Marked @unchecked Sendable because:
/// - All mutable state access goes through actor-isolated ToolRegistry
/// - Transport is used synchronously within the run loop
/// - Server is created once and run from a single async context
public final class MCPServer: @unchecked Sendable {
    public let registry: ToolRegistry
    public let transport: StdioTransport

    private let serverName: String
    private let serverVersion: String

    public init(name: String = "swift-mcp", version: String = "0.1.0") {
        self.serverName = name
        self.serverVersion = version
        self.registry = ToolRegistry()
        self.transport = StdioTransport()
    }

    /// Register a tool with a handler (async due to actor isolation)
    public func registerTool(
        name: String,
        description: String,
        inputSchema: ToolDefinition.InputSchema = .empty,
        handler: @escaping ToolRegistry.ToolHandler
    ) async {
        let tool = ToolDefinition(name: name, description: description, inputSchema: inputSchema)
        await registry.register(tool, handler: handler)
    }

    /// Run the server loop
    public func run() async {
        while let request = transport.readRequest() {
            await handleRequest(request)
        }
    }

    // MARK: - Request Handling

    private func handleRequest(_ request: JSONRPCRequest) async {
        switch request.method {
        case "initialize":
            handleInitialize(request)
        case "notifications/initialized":
            // Client acknowledged initialization - nothing to do
            return
        case "tools/list":
            await handleToolsList(request)
        case "tools/call":
            await handleToolsCall(request)
        default:
            if await registry.hasMethod(request.method) {
                await handleDirectToolCall(request)
            } else if let id = request.id {
                transport.writeError(id: id, code: -32601, message: "Method not found: \(request.method)")
            }
        }
    }

    private func handleInitialize(_ request: JSONRPCRequest) {
        guard let id = request.id else { return }
        transport.writeSuccess(id: id, result: InitializeResult(name: serverName, version: serverVersion))
    }

    private func handleToolsList(_ request: JSONRPCRequest) async {
        guard let id = request.id else { return }
        let tools = await registry.listTools()
        transport.writeSuccess(id: id, result: ToolsListResult(tools: tools))
    }

    private func handleToolsCall(_ request: JSONRPCRequest) async {
        guard let id = request.id else { return }
        guard let params = request.params,
              let name = params["name"]?.string() else {
            transport.writeError(id: id, code: -32602, message: "Missing 'name' parameter")
            return
        }

        let toolParams = params["arguments"]?.dict()
        let anyCodableParams = toolParams?.mapValues { AnyCodable($0) }

        do {
            let result = try await registry.dispatch(name, params: anyCodableParams)
            transport.writeSuccess(id: id, result: result.response)
        } catch {
            transport.writeError(id: id, code: -32603, message: "Tool execution failed: \(error)")
        }
    }

    private func handleDirectToolCall(_ request: JSONRPCRequest) async {
        guard let id = request.id else { return }
        do {
            let result = try await registry.dispatch(request.method, params: request.params)
            transport.writeSuccess(id: id, result: result.response)
        } catch {
            transport.writeError(id: id, code: -32603, message: "Tool execution failed: \(error)")
        }
    }
}

// MARK: - Protocol Response Types

struct InitializeResult: Encodable {
    let protocolVersion = "2025-06-18"
    let serverInfo: ServerInfo
    let capabilities = Capabilities()

    init(name: String, version: String) {
        self.serverInfo = ServerInfo(name: name, version: version)
    }

    struct ServerInfo: Encodable {
        let name: String
        let version: String
    }

    struct Capabilities: Encodable {
        let tools = ToolsCapability()
    }

    struct ToolsCapability: Encodable {
        let listChanged = false
    }
}

struct ToolsListResult: Encodable {
    let tools: [ToolDefinition]
}
