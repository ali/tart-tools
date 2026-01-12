import Foundation
import SwiftMCP

/// Tart-specific errors that can be converted to MCPError
enum TartError: Error {
    case vmNotFound
    case vmNotRunning
    case vmAlreadyRunning
    case commandFailed(String)
    case timeout
    case invalidParameter

    /// Convert to MCPError for protocol responses
    var mcpError: MCPError {
        switch self {
        case .vmNotFound:
            return MCPError.custom(code: "VM_NOT_FOUND", message: "Virtual machine not found")
        case .vmNotRunning:
            return MCPError.custom(code: "VM_NOT_RUNNING", message: "Virtual machine is not running")
        case .vmAlreadyRunning:
            return MCPError.custom(code: "VM_ALREADY_RUNNING", message: "Virtual machine is already running")
        case .commandFailed(let message):
            return MCPError.custom(code: "COMMAND_FAILED", message: message)
        case .timeout:
            return MCPError.timeout
        case .invalidParameter:
            return MCPError.invalidParameter
        }
    }
}

/// Convenience extension for ToolResult
extension ToolResult {
    /// Create a failure result from a TartError
    static func failure(_ error: TartError) -> ToolResult {
        .failure(error.mcpError)
    }
}
