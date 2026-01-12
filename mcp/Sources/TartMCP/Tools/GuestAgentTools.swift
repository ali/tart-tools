import Foundation
import SwiftMCP

/// Guest agent tools for executing commands inside VMs
extension ToolRegistry {

    /// Register all guest agent tools
    func registerGuestAgentTools(runner: ProcessRunner) {
        registerWaitReady(runner: runner)
        registerExec(runner: runner)
        registerExecScript(runner: runner)
        registerScreenshot(runner: runner)
        registerReadFile(runner: runner)
        registerWriteFile(runner: runner)
    }

    // MARK: - tart_wait_ready

    private func registerWaitReady(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_wait_ready",
                description: "Wait for a VM's guest agent to be ready",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "timeout": .init(type: "integer", description: "Timeout in seconds (default: 120)", default: 120)
                    ],
                    required: ["name"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let timeout = params?["timeout"]?.int() ?? 120

            // Try a simple command to check if guest agent is ready
            let startTime = Date()
            let maxTime = startTime.addingTimeInterval(TimeInterval(timeout))

            while Date() < maxTime {
                let result = try await runner.runTart(["exec", name, "--", "echo", "ready"], timeout: 10)

                if result.succeeded && result.stdout.contains("ready") {
                    let elapsed = Int(Date().timeIntervalSince(startTime) * 1000)
                    return .success(WaitReadyResult(name: name, ready: true, waitedMs: elapsed))
                }

                // Wait a bit before retrying
                try? await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
            }

            return .failure(MCPError.custom(code: "GUEST_AGENT_NOT_READY", message: "Guest agent not ready after \(timeout) seconds"))
        }
    }

    // MARK: - tart_exec

    private func registerExec(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_exec",
                description: "Execute a command in a VM via guest agent",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "command": .init(type: "array", description: "Command and arguments as array (e.g., [\"ls\", \"-la\"])"),
                        "workdir": .init(type: "string", description: "Working directory inside VM"),
                        "timeout": .init(type: "integer", description: "Timeout in seconds (default: 120)", default: 120)
                    ],
                    required: ["name", "command"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string(),
                  let cmdArray = params?["command"]?.array() as? [String],
                  !cmdArray.isEmpty else {
                return .failure(MCPError.invalidParameter)
            }

            let timeout = params?["timeout"]?.int() ?? 120

            var args = ["exec", name]

            // Add working directory if specified
            if let workdir = params?["workdir"]?.string() {
                args.append(contentsOf: ["-w", workdir])
            }

            args.append("--")
            args.append(contentsOf: cmdArray)

            let result = try await runner.runTart(args, timeout: TimeInterval(timeout))

            return .success(ExecResult(
                name: name,
                exitCode: Int(result.exitCode),
                stdout: result.stdout,
                stderr: result.stderr,
                durationMs: result.durationMs
            ))
        }
    }

    // MARK: - tart_exec_script

    private func registerExecScript(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_exec_script",
                description: "Execute a shell script in a VM",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "script": .init(type: "string", description: "Shell script content"),
                        "shell": .init(type: "string", description: "Shell to use (default: /bin/bash)", default: "/bin/bash"),
                        "workdir": .init(type: "string", description: "Working directory inside VM"),
                        "timeout": .init(type: "integer", description: "Timeout in seconds (default: 300)", default: 300)
                    ],
                    required: ["name", "script"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string(),
                  let script = params?["script"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let shell = params?["shell"]?.string() ?? "/bin/bash"
            let timeout = params?["timeout"]?.int() ?? 300

            var args = ["exec", name]

            if let workdir = params?["workdir"]?.string() {
                args.append(contentsOf: ["-w", workdir])
            }

            args.append("--")
            args.append(shell)
            args.append("-c")
            args.append(script)

            let result = try await runner.runTart(args, timeout: TimeInterval(timeout))

            return .success(ExecResult(
                name: name,
                exitCode: Int(result.exitCode),
                stdout: result.stdout,
                stderr: result.stderr,
                durationMs: result.durationMs
            ))
        }
    }

    // MARK: - tart_screenshot

    private func registerScreenshot(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_screenshot",
                description: "Take a screenshot of the VM display. The screenshot is saved to a shared directory and the path is returned.",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "outputDir": .init(type: "string", description: "Host directory for output (must be shared with VM)"),
                        "filename": .init(type: "string", description: "Output filename (default: screenshot.png)", default: "screenshot.png")
                    ],
                    required: ["name", "outputDir"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string(),
                  let outputDir = params?["outputDir"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let filename = params?["filename"]?.string() ?? "screenshot.png"

            // Path inside VM (shared directory is at /Volumes/My Shared Files/)
            // Assume the shared dir is mounted at the same name as the host dir basename
            let sharedDirName = URL(fileURLWithPath: outputDir).lastPathComponent
            let vmPath = "/Volumes/My Shared Files/\(sharedDirName)/\(filename)"

            // Take screenshot using screencapture inside VM
            let result = try await runner.runTart([
                "exec", name, "--",
                "screencapture", "-x", vmPath
            ], timeout: 30)

            if !result.succeeded {
                if let error = ErrorMapper.mapError(result) {
                    return .failure(error)
                }
                return .failure(MCPError.custom(code: "SCREENSHOT_FAILED", message: result.stderr))
            }

            let hostPath = "\(outputDir)/\(filename)"
            return .success(ScreenshotResult(name: name, path: hostPath, vmPath: vmPath))
        }
    }

    // MARK: - tart_read_file

    private func registerReadFile(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_read_file",
                description: "Read a file from the VM via shared directory",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "vmPath": .init(type: "string", description: "Path inside VM"),
                        "maxSize": .init(type: "integer", description: "Max bytes to read (default: 1MB)", default: 1048576)
                    ],
                    required: ["name", "vmPath"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string(),
                  let vmPath = params?["vmPath"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let maxSize = params?["maxSize"]?.int() ?? 1048576

            // Use cat to read the file
            let result = try await runner.runTart([
                "exec", name, "--",
                "head", "-c", String(maxSize), vmPath
            ], timeout: 30)

            if !result.succeeded {
                return .failure(MCPError.custom(code: "READ_FAILED", message: result.stderr))
            }

            return .success(ReadFileResult(
                name: name,
                path: vmPath,
                content: result.stdout,
                size: result.stdout.utf8.count
            ))
        }
    }

    // MARK: - tart_write_file

    private func registerWriteFile(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_write_file",
                description: "Write a file to the VM via shared directory",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "vmPath": .init(type: "string", description: "Path inside VM"),
                        "content": .init(type: "string", description: "File content to write"),
                        "mode": .init(type: "string", description: "File permissions (default: 0644)", default: "0644")
                    ],
                    required: ["name", "vmPath", "content"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string(),
                  let vmPath = params?["vmPath"]?.string(),
                  let content = params?["content"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let mode = params?["mode"]?.string() ?? "0644"

            // Use tee to write the file, with base64 encoding to handle special chars
            let base64Content = Data(content.utf8).base64EncodedString()

            let script = """
            echo '\(base64Content)' | base64 -d > '\(vmPath)' && chmod \(mode) '\(vmPath)'
            """

            let result = try await runner.runTart([
                "exec", name, "--",
                "/bin/bash", "-c", script
            ], timeout: 30)

            if !result.succeeded {
                return .failure(MCPError.custom(code: "WRITE_FAILED", message: result.stderr))
            }

            return .success(WriteFileResult(
                name: name,
                path: vmPath,
                size: content.utf8.count
            ))
        }
    }
}

// MARK: - Result Types

struct WaitReadyResult: Encodable {
    let name: String
    let ready: Bool
    let waitedMs: Int
}

struct ExecResult: Encodable {
    let name: String
    let exitCode: Int
    let stdout: String
    let stderr: String
    let durationMs: Int
}

struct ScreenshotResult: Encodable {
    let name: String
    let path: String
    let vmPath: String
}

struct ReadFileResult: Encodable {
    let name: String
    let path: String
    let content: String
    let size: Int
}

struct WriteFileResult: Encodable {
    let name: String
    let path: String
    let size: Int
}
