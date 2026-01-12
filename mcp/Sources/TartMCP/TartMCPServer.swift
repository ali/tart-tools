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

    /// Initialize with optional custom state store directory (for testing)
    init(stateDirectory: URL? = nil) {
        self.server = MCPServer(name: "tart-mcp", version: "0.1.0")
        self.processRunner = ProcessRunner()
        self.sshKeyManager = SSHKeyManager()
        self.stateStore = stateDirectory.map { StateStore(directory: $0) } ?? StateStore()
        self.nameAllocator = NameAllocator(store: stateStore)

        registerAllTools()
    }

    private func registerAllTools() {
        // Register ping tool for testing
        server.registerTool(
            name: "ping",
            description: "Test connectivity to the MCP server",
            inputSchema: .empty
        ) { _ in
            .success(["pong": true])
        }

        // Register all Tart tools via extensions
        server.registry.registerLifecycleTools(runner: processRunner)
        server.registry.registerInfoTools(runner: processRunner)
        server.registry.registerGuestAgentTools(runner: processRunner)
        server.registry.registerSSHTools(runner: processRunner, keyManager: sshKeyManager)
        server.registry.registerConvenienceTools(runner: processRunner, store: stateStore, nameAllocator: nameAllocator)
    }

    /// Run the server
    func run() async {
        await server.run()
    }
}
