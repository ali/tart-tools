import Foundation
import SwiftMCP
import Darwin

/// Entry point for tart-mcp server
@main
struct TartMCPMain {
    /// Signal sources must be retained to stay active.
    /// Note: nonisolated(unsafe) is acceptable because this is only written once during
    /// synchronous setup before any async code runs, and only read to retain references.
    private nonisolated(unsafe) static var signalSources: [DispatchSourceSignal] = []

    static func main() async {
        // Set up signal handling for graceful shutdown
        setupSignalHandling()

        let server = await TartMCPServer.create()

        // Log startup to stderr (stdout is for JSON-RPC)
        FileHandle.standardError.write("tart-mcp server started\n".data(using: .utf8)!)

        await server.run()

        // Clean exit (reached when stdin closes)
        FileHandle.standardError.write("tart-mcp server stopped\n".data(using: .utf8)!)
    }

    /// Set up handlers for SIGINT and SIGTERM
    /// Note: These call exit(0) immediately since stdio servers have no cleanup path.
    /// The client (Claude Code) manages VM lifecycle independently.
    private static func setupSignalHandling() {
        // Ignore default signal behavior
        signal(SIGINT, SIG_IGN)
        signal(SIGTERM, SIG_IGN)

        // Set up dispatch sources for signals (must retain references)
        let sigintSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        sigintSource.setEventHandler {
            FileHandle.standardError.write("\nReceived SIGINT, shutting down...\n".data(using: .utf8)!)
            exit(0)
        }
        sigintSource.resume()
        signalSources.append(sigintSource)

        let sigtermSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        sigtermSource.setEventHandler {
            FileHandle.standardError.write("Received SIGTERM, shutting down...\n".data(using: .utf8)!)
            exit(0)
        }
        sigtermSource.resume()
        signalSources.append(sigtermSource)
    }
}
