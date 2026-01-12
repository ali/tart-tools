import Foundation

/// Result of running a process
struct ProcessResult {
    let exitCode: Int32
    let stdout: String
    let stderr: String
    let durationMs: Int

    var succeeded: Bool { exitCode == 0 }
}

/// Runs CLI commands with proper error handling
/// Note: Sendable because the only stored state is the immutable environment dictionary.
/// Process execution happens within async methods and doesn't share state between calls.
final class ProcessRunner: Sendable {
    private let environment: [String: String]

    init(environment: [String: String]? = nil) {
        // Merge custom environment with current, ensuring PATH includes common locations
        var env = ProcessInfo.processInfo.environment
        if let custom = environment {
            for (key, value) in custom {
                env[key] = value
            }
        }
        // Ensure Homebrew paths are included for tart
        if let path = env["PATH"], !path.contains("/opt/homebrew/bin") {
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + path
        }
        self.environment = env
    }

    /// Run a command and capture output
    /// Note: Uses synchronous process execution wrapped in a Task to avoid blocking the main thread.
    /// Output is collected after termination to avoid Swift 6 concurrency issues with mutable captured state.
    func run(_ executable: String, arguments: [String] = [], timeout: TimeInterval = 120) async throws -> ProcessResult {
        // Run the blocking process work on a detached task to not block the cooperative thread pool
        try await Task.detached { [environment] in
            let start = Date()

            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.environment = environment

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            try process.run()
            process.waitUntilExit()

            // Read all output after process terminates (avoids concurrency issues)
            let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()

            let durationMs = Int(Date().timeIntervalSince(start) * 1000)
            return ProcessResult(
                exitCode: process.terminationStatus,
                stdout: String(data: stdoutData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                stderr: String(data: stderrData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                durationMs: durationMs
            )
        }.value
    }

    /// Run tart CLI command
    func runTart(_ arguments: [String], timeout: TimeInterval = 120) async throws -> ProcessResult {
        // First try to find tart in PATH
        let which = Process()
        which.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        which.arguments = ["tart"]
        which.environment = environment

        let whichPipe = Pipe()
        which.standardOutput = whichPipe

        try which.run()
        which.waitUntilExit()

        let tartPath: String
        if which.terminationStatus == 0 {
            tartPath = String(data: whichPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "/opt/homebrew/bin/tart"
        } else {
            tartPath = "/opt/homebrew/bin/tart"
        }

        return try await run(tartPath, arguments: arguments, timeout: timeout)
    }
}
