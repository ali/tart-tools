import Foundation
import SwiftMCP

/// Lifecycle tools for VM management: clone, run, stop, delete
extension ToolRegistry {

    /// Register all lifecycle tools
    func registerLifecycleTools(runner: ProcessRunner) {
        registerClone(runner: runner)
        registerRun(runner: runner)
        registerStop(runner: runner)
        registerDelete(runner: runner)
    }

    // MARK: - tart_clone

    private func registerClone(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_clone",
                description: "Clone a VM from an image or existing VM",
                inputSchema: .init(
                    properties: [
                        "source": .init(type: "string", description: "Source image (e.g., ghcr.io/cirruslabs/macos-sequoia-base:latest) or existing VM name"),
                        "name": .init(type: "string", description: "Name for the new VM")
                    ],
                    required: ["source", "name"]
                )
            )
        ) { [runner] params in
            guard let source = params?["source"]?.string(),
                  let name = params?["name"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let result = try await runner.runTart(["clone", source, name])

            if let error = ErrorMapper.mapError(result) {
                return .failure(error)
            }

            return .success(CloneResult(name: name, source: source, durationMs: result.durationMs))
        }
    }

    // MARK: - tart_run

    private func registerRun(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_run",
                description: "Start a VM (headless by default)",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "noGraphics": .init(type: "boolean", description: "Run headless (default: true)", default: true),
                        "dirs": .init(type: "array", description: "Shared directories as [\"name:/host/path\", ...]"),
                        "rosetta": .init(type: "boolean", description: "Enable Rosetta for x86_64 emulation", default: false)
                    ],
                    required: ["name"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            var args = ["run", name]

            // Headless by default
            let noGraphics = params?["noGraphics"]?.bool() ?? true
            if noGraphics {
                args.append("--no-graphics")
            }

            // Rosetta
            if params?["rosetta"]?.bool() == true {
                args.append("--rosetta")
            }

            // Shared directories
            if let dirs = params?["dirs"]?.array() as? [String] {
                for dir in dirs {
                    args.append(contentsOf: ["--dir", dir])
                }
            }

            // Run in background - tart run blocks, so we need async handling
            // For now, use a short timeout to check if it starts
            // TODO: Implement proper background process handling
            let result = try await runner.runTart(args, timeout: 5)

            // tart run doesn't exit on success - timeout is expected
            // A quick exit with error means failure
            if result.exitCode != 0 && result.durationMs < 4000 {
                if let error = ErrorMapper.mapError(result) {
                    return .failure(error)
                }
            }

            return .success(RunResult(name: name, started: true))
        }
    }

    // MARK: - tart_stop

    private func registerStop(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_stop",
                description: "Stop a running VM",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "timeout": .init(type: "integer", description: "Timeout in seconds before force stop (default: 30)", default: 30)
                    ],
                    required: ["name"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            var args = ["stop", name]

            if let timeout = params?["timeout"]?.int() {
                args.append(contentsOf: ["--timeout", String(timeout)])
            }

            let result = try await runner.runTart(args)

            if let error = ErrorMapper.mapError(result) {
                return .failure(error)
            }

            return .success(StopResult(name: name, stopped: true, durationMs: result.durationMs))
        }
    }

    // MARK: - tart_delete

    private func registerDelete(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_delete",
                description: "Delete a VM",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name")
                    ],
                    required: ["name"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let result = try await runner.runTart(["delete", name])

            if let error = ErrorMapper.mapError(result) {
                return .failure(error)
            }

            return .success(DeleteResult(name: name, deleted: true))
        }
    }
}

// MARK: - Result Types

struct CloneResult: Encodable {
    let name: String
    let source: String
    let durationMs: Int
}

struct RunResult: Encodable {
    let name: String
    let started: Bool
}

struct StopResult: Encodable {
    let name: String
    let stopped: Bool
    let durationMs: Int
}

struct DeleteResult: Encodable {
    let name: String
    let deleted: Bool
}
