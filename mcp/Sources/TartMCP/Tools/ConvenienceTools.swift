import Foundation
import SwiftMCP

/// High-level convenience tools for common workflows
extension ToolRegistry {

    /// Register all convenience tools
    func registerConvenienceTools(runner: ProcessRunner, store: StateStore, nameAllocator: NameAllocator) {
        registerWorkspace(runner: runner, store: store, nameAllocator: nameAllocator)
        registerCleanup(runner: runner, store: store)
    }

    // MARK: - tart_workspace

    private func registerWorkspace(runner: ProcessRunner, store: StateStore, nameAllocator: NameAllocator) {
        register(
            ToolDefinition(
                name: "tart_workspace",
                description: "Create a ready-to-use VM workspace: clone → configure → run → wait for guest agent. Returns when VM is ready for commands.",
                inputSchema: .init(
                    properties: [
                        "image": .init(type: "string", description: "Source image (e.g., ghcr.io/cirruslabs/macos-sequoia-base:latest)"),
                        "name": .init(type: "string", description: "VM name (optional, auto-generated if not provided)"),
                        "cpu": .init(type: "integer", description: "Number of CPU cores (default: 4)", default: 4),
                        "memory": .init(type: "integer", description: "Memory in MB (default: 8192)", default: 8192),
                        "dirs": .init(type: "array", description: "Shared directories as [\"name:/host/path\", ...]"),
                        "ttlSeconds": .init(type: "integer", description: "Auto-cleanup after N seconds of inactivity (default: 3600)", default: 3600),
                        "owner": .init(type: "string", description: "Owner/agent identifier for tracking"),
                        "waitTimeout": .init(type: "integer", description: "Seconds to wait for guest agent (default: 300)", default: 300)
                    ],
                    required: ["image"]
                )
            )
        ) { [runner, store, nameAllocator] params in
            guard let image = params?["image"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let cpu = params?["cpu"]?.int() ?? 4
            let memory = params?["memory"]?.int() ?? 8192
            let ttlSeconds = params?["ttlSeconds"]?.int() ?? 3600
            let owner = params?["owner"]?.string()
            let waitTimeout = params?["waitTimeout"]?.int() ?? 300
            let dirs = params?["dirs"]?.array() as? [String] ?? []

            // Generate or use provided name
            let vmName: String
            if let providedName = params?["name"]?.string() {
                vmName = providedName
            } else {
                do {
                    vmName = try nameAllocator.allocate(hint: owner)
                } catch {
                    return .failure(MCPError.custom(code: "NAME_ALLOCATION_FAILED", message: "Failed to allocate VM name: \(error)"))
                }
            }

            // Check if name is already in use
            do {
                if try store.isNameInUse(vmName) {
                    return .failure(MCPError.custom(code: "NAME_IN_USE", message: "VM name '\(vmName)' is already in use"))
                }
            } catch {
                return .failure(MCPError.custom(code: "STATE_CHECK_FAILED", message: "Failed to check state: \(error)"))
            }

            // Create record
            var record = VMRecord(
                name: vmName,
                source: image,
                status: .creating,
                ttlSeconds: ttlSeconds,
                owner: owner,
                sharedDirs: dirs.compactMap { dir -> SharedDir? in
                    let parts = dir.components(separatedBy: ":")
                    guard parts.count >= 2 else { return nil }
                    let readOnly = parts.count > 2 && parts[2] == "ro"
                    return SharedDir(name: parts[0], hostPath: parts[1], readOnly: readOnly)
                }
            )

            do {
                try store.upsert(record)
            } catch {
                return .failure(MCPError.custom(code: "STATE_SAVE_FAILED", message: "Failed to save state: \(error)"))
            }

            // Step 1: Clone
            let cloneResult = try await runner.runTart(["clone", image, vmName], timeout: 600)
            if !cloneResult.succeeded {
                record.status = .failed
                try? store.upsert(record)
                if let error = ErrorMapper.mapError(cloneResult) {
                    return .failure(error)
                }
                return .failure(MCPError.custom(code: "CLONE_FAILED", message: cloneResult.stderr))
            }

            // Step 2: Configure (CPU and memory)
            var setArgs = ["set", vmName]
            setArgs.append(contentsOf: ["--cpu", String(cpu)])
            setArgs.append(contentsOf: ["--memory", String(memory)])

            let setResult = try await runner.runTart(setArgs, timeout: 30)
            if !setResult.succeeded {
                // Non-fatal, continue
                FileHandle.standardError.write("Warning: Failed to set VM config: \(setResult.stderr)\n".data(using: .utf8)!)
            }

            // Step 3: Run
            var runArgs = ["run", vmName, "--no-graphics"]
            for dir in record.sharedDirs {
                runArgs.append(contentsOf: ["--dir", dir.tartDirArg])
            }

            // tart run blocks, so we just verify it starts
            let runResult = try await runner.runTart(runArgs, timeout: 10)
            // Expected to "fail" with timeout since tart run blocks
            if runResult.exitCode != 0 && runResult.durationMs < 5000 {
                record.status = .failed
                try? store.upsert(record)
                return .failure(MCPError.custom(code: "RUN_FAILED", message: runResult.stderr))
            }

            record.status = .running
            try? store.upsert(record)

            // Step 4: Wait for guest agent
            let waitStart = Date()
            let waitEnd = waitStart.addingTimeInterval(TimeInterval(waitTimeout))

            while Date() < waitEnd {
                let execResult = try await runner.runTart(["exec", vmName, "--", "echo", "ready"], timeout: 10)
                if execResult.succeeded && execResult.stdout.contains("ready") {
                    record.status = .ready
                    record.touch()
                    try? store.upsert(record)

                    let totalMs = Int(Date().timeIntervalSince(waitStart) * 1000) + cloneResult.durationMs
                    return .success(WorkspaceResult(
                        name: vmName,
                        image: image,
                        status: "ready",
                        cpu: cpu,
                        memory: memory,
                        sharedDirs: dirs,
                        ttlSeconds: ttlSeconds,
                        durationMs: totalMs
                    ))
                }

                try? await Task.sleep(nanoseconds: 3_000_000_000) // 3 seconds
            }

            // Guest agent didn't respond in time
            record.status = .running // Still running, just agent not ready
            try? store.upsert(record)

            return .failure(MCPError.custom(
                code: "GUEST_AGENT_TIMEOUT",
                message: "VM is running but guest agent did not respond within \(waitTimeout) seconds. VM name: \(vmName)"
            ))
        }
    }

    // MARK: - tart_cleanup

    private func registerCleanup(runner: ProcessRunner, store: StateStore) {
        register(
            ToolDefinition(
                name: "tart_cleanup",
                description: "Stop and delete a VM, removing all traces",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "force": .init(type: "boolean", description: "Force stop without graceful shutdown", default: false)
                    ],
                    required: ["name"]
                )
            )
        ) { [runner, store] params in
            guard let name = params?["name"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let force = params?["force"]?.bool() ?? false

            // Update state
            if let record = try? store.getByName(name) {
                try? store.updateStatus(id: record.id, status: .deleting)
            }

            var errors: [String] = []

            // Step 1: Stop
            var stopArgs = ["stop", name]
            if force {
                stopArgs.append(contentsOf: ["--timeout", "0"])
            } else {
                stopArgs.append(contentsOf: ["--timeout", "30"])
            }

            let stopResult = try await runner.runTart(stopArgs, timeout: 60)
            if !stopResult.succeeded && !stopResult.stderr.lowercased().contains("not running") {
                errors.append("Stop: \(stopResult.stderr)")
            }

            // Step 2: Delete
            let deleteResult = try await runner.runTart(["delete", name], timeout: 30)
            if !deleteResult.succeeded {
                errors.append("Delete: \(deleteResult.stderr)")
            }

            // Step 3: Remove from state
            try? store.removeByName(name)

            if !errors.isEmpty && !deleteResult.succeeded {
                return .failure(MCPError.custom(code: "CLEANUP_PARTIAL", message: errors.joined(separator: "; ")))
            }

            return .success(CleanupResult(
                name: name,
                stopped: stopResult.succeeded || stopResult.stderr.lowercased().contains("not running"),
                deleted: deleteResult.succeeded,
                warnings: errors.isEmpty ? nil : errors
            ))
        }
    }
}

// MARK: - Result Types

struct WorkspaceResult: Encodable {
    let name: String
    let image: String
    let status: String
    let cpu: Int
    let memory: Int
    let sharedDirs: [String]
    let ttlSeconds: Int
    let durationMs: Int
}

struct CleanupResult: Encodable {
    let name: String
    let stopped: Bool
    let deleted: Bool
    let warnings: [String]?
}
