import Foundation

let server = MCPServer()

// Use Task for async entry point
Task {
    await server.run()
}

// Keep the run loop alive
RunLoop.main.run()
