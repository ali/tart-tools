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
final class ProcessRunner {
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
    func run(_ executable: String, arguments: [String] = [], timeout: TimeInterval = 120) async throws -> ProcessResult {
        let start = Date()

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        // Run in background task to avoid blocking
        return try await withCheckedThrowingContinuation { continuation in
            var stdoutData = Data()
            var stderrData = Data()

            // Collect stdout
            stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if !data.isEmpty {
                    stdoutData.append(data)
                }
            }

            // Collect stderr
            stderrPipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if !data.isEmpty {
                    stderrData.append(data)
                }
            }

            process.terminationHandler = { process in
                // Stop reading
                stdoutPipe.fileHandleForReading.readabilityHandler = nil
                stderrPipe.fileHandleForReading.readabilityHandler = nil

                // Drain remaining data
                stdoutData.append(stdoutPipe.fileHandleForReading.readDataToEndOfFile())
                stderrData.append(stderrPipe.fileHandleForReading.readDataToEndOfFile())

                let durationMs = Int(Date().timeIntervalSince(start) * 1000)
                let result = ProcessResult(
                    exitCode: process.terminationStatus,
                    stdout: String(data: stdoutData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                    stderr: String(data: stderrData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                    durationMs: durationMs
                )
                continuation.resume(returning: result)
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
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
