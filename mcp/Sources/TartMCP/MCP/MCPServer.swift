import Foundation

/// MCP Server that handles JSON-RPC over stdio
final class MCPServer {
    let registry: ToolRegistry
    let transport: JSONRPCTransport
    let processRunner: ProcessRunner
    let sshKeyManager: SSHKeyManager
    let stateStore: StateStore
    let nameAllocator: NameAllocator

    init() {
        self.registry = ToolRegistry()
        self.transport = JSONRPCTransport()
        self.processRunner = ProcessRunner()
        self.sshKeyManager = SSHKeyManager()
        self.stateStore = StateStore()
        self.nameAllocator = NameAllocator(store: stateStore)

        registerBuiltInTools()
    }

    /// Register built-in tools
    private func registerBuiltInTools() {
        // Ping tool for testing connectivity
        registry.register(
            ToolDefinition(
                name: "ping",
                description: "Test connectivity to the MCP server",
                inputSchema: .init(properties: [:], required: [])
            )
        ) { _ in
            .success(["pong": true])
        }

        // Lifecycle tools: clone, run, stop, delete
        registry.registerLifecycleTools(runner: processRunner)

        // Info tools: list, get, set, ip
        registry.registerInfoTools(runner: processRunner)

        // Guest agent tools: exec, screenshot, file I/O
        registry.registerGuestAgentTools(runner: processRunner)

        // SSH fallback tools: ssh, scp, tunnel
        registry.registerSSHTools(runner: processRunner, keyManager: sshKeyManager)

        // Convenience tools: workspace, cleanup
        registry.registerConvenienceTools(runner: processRunner, store: stateStore, nameAllocator: nameAllocator)
    }

    /// Run the server loop
    func run() async {
        while let request = transport.readRequest() {
            await handleRequest(request)
        }
    }

    /// Handle a single JSON-RPC request
    private func handleRequest(_ request: JSONRPCRequest) async {
        // Handle MCP protocol methods
        switch request.method {
        case "initialize":
            handleInitialize(request)
        case "notifications/initialized":
            // Client acknowledged initialization - nothing to do
            return
        case "tools/list":
            handleToolsList(request)
        case "tools/call":
            await handleToolsCall(request)
        default:
            // Check if it's a registered tool (direct call)
            if registry.hasMethod(request.method) {
                await handleDirectToolCall(request)
            } else if let id = request.id {
                transport.writeError(id: id, code: -32601, message: "Method not found: \(request.method)")
            }
            // If no id (notification), silently ignore unknown methods
        }
    }

    /// Handle MCP initialize
    private func handleInitialize(_ request: JSONRPCRequest) {
        guard let id = request.id else { return }  // Requests must have id
        transport.writeSuccess(id: id, result: InitializeResult())
    }

    /// Handle tools/list
    private func handleToolsList(_ request: JSONRPCRequest) {
        guard let id = request.id else { return }
        transport.writeSuccess(id: id, result: ToolsListResult(tools: registry.listTools()))
    }

    /// Handle tools/call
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

    /// Handle direct tool call (method is the tool name)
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
    let serverInfo = ServerInfo()
    let capabilities = Capabilities()

    struct ServerInfo: Encodable {
        let name = "tart-mcp"
        let version = "0.1.0"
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
