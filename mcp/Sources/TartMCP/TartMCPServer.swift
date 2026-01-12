import Foundation
import SwiftMCP

/// Factory to create a fully configured TartMCP server
/// Used both by main.swift and tests
struct TartMCPServer {
    let server: MCPServer
    let processRunner: ProcessRunner
    let sshKeyManager: SSHKeyManager
    let stateStore: StateStore
    let nameAllocator: NameAllocator

    /// Create a new TartMCPServer (async factory method)
    /// Registration is async due to actor-based ToolRegistry
    static func create(stateDirectory: URL? = nil) async -> TartMCPServer {
        let server = MCPServer(name: "tart-mcp", version: "0.1.0")
        let processRunner = ProcessRunner()
        let sshKeyManager = SSHKeyManager()
        let stateStore = stateDirectory.map { StateStore(directory: $0) } ?? StateStore()
        let nameAllocator = NameAllocator(store: stateStore)

        // Register ping tool for testing
        await server.registerTool(
            name: "ping",
            description: "Test connectivity to the MCP server",
            inputSchema: .empty
        ) { _ in
            .success(["pong": true])
        }

        // Register all Tart tools via extensions
        await server.registry.registerLifecycleTools(runner: processRunner)
        await server.registry.registerInfoTools(runner: processRunner)
        await server.registry.registerGuestAgentTools(runner: processRunner)
        await server.registry.registerSSHTools(runner: processRunner, keyManager: sshKeyManager)
        await server.registry.registerConvenienceTools(runner: processRunner, store: stateStore, nameAllocator: nameAllocator)

        return TartMCPServer(
            server: server,
            processRunner: processRunner,
            sshKeyManager: sshKeyManager,
            stateStore: stateStore,
            nameAllocator: nameAllocator
        )
    }

    /// Run the server
    func run() async {
        await server.run()
    }
}
