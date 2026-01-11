import Foundation

/// Maps CLI errors to MCP error codes
struct ErrorMapper {
    /// Map a ProcessResult to an MCPError if it failed
    static func mapError(_ result: ProcessResult) -> MCPError? {
        guard !result.succeeded else { return nil }

        let stderr = result.stderr.lowercased()
        let stdout = result.stdout.lowercased()
        let combined = stderr + " " + stdout

        // VM not found
        if combined.contains("does not exist") ||
            combined.contains("not found") ||
            combined.contains("no such vm") {
            return .vmNotFound
        }

        // VM not running
        if combined.contains("is not running") ||
            combined.contains("not running") {
            return .vmNotRunning
        }

        // VM already running
        if combined.contains("already running") ||
            combined.contains("is running") {
            return .vmAlreadyRunning
        }

        // Timeout
        if combined.contains("timeout") ||
            combined.contains("timed out") {
            return .timeout
        }

        // Invalid parameter
        if combined.contains("invalid") ||
            combined.contains("unknown option") ||
            combined.contains("unrecognized") {
            return .invalidParameter
        }

        // Generic command failure
        return MCPError.custom(
            code: "COMMAND_FAILED",
            message: result.stderr.isEmpty ? "Command failed with exit code \(result.exitCode)" : result.stderr
        )
    }
}
