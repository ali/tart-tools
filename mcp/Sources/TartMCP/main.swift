import Foundation
import SwiftMCP

// Create fully configured TartMCP server
let tartServer = TartMCPServer()

// Use Task for async entry point
Task {
    await tartServer.run()
}

// Keep the run loop alive
RunLoop.main.run()
