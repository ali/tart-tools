import Foundation
import SwiftMCP

/// Info tools for querying VM state: list, get, set, ip
extension ToolRegistry {

    /// Register all info tools
    func registerInfoTools(runner: ProcessRunner) {
        registerList(runner: runner)
        registerGet(runner: runner)
        registerSet(runner: runner)
        registerIP(runner: runner)
    }

    // MARK: - tart_list

    private func registerList(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_list",
                description: "List all VMs",
                inputSchema: .init(
                    properties: [
                        "source": .init(type: "string", description: "Filter by source: 'local' or 'oci'", enum: ["local", "oci"])
                    ],
                    required: []
                )
            )
        ) { [runner] params in
            var args = ["list", "--format", "json"]

            if let source = params?["source"]?.string() {
                args.append(contentsOf: ["--source", source])
            }

            let result = try await runner.runTart(args)

            if let error = ErrorMapper.mapError(result) {
                return .failure(error)
            }

            // Parse the JSON output
            guard let data = result.stdout.data(using: .utf8),
                  let vms = try? JSONDecoder().decode([VMListEntry].self, from: data) else {
                return .success(ListResult(vms: [], raw: result.stdout))
            }

            return .success(ListResult(vms: vms, raw: nil))
        }
    }

    // MARK: - tart_get

    private func registerGet(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_get",
                description: "Get VM configuration and state",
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

            let result = try await runner.runTart(["get", name])

            if let error = ErrorMapper.mapError(result) {
                return .failure(error)
            }

            // Parse the output - tart get outputs key=value pairs
            var config: [String: String] = [:]
            for line in result.stdout.components(separatedBy: "\n") {
                let parts = line.components(separatedBy: ":")
                if parts.count >= 2 {
                    let key = parts[0].trimmingCharacters(in: .whitespaces)
                    let value = parts.dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespaces)
                    config[key] = value
                }
            }

            return .success(GetResult(name: name, config: config, raw: result.stdout))
        }
    }

    // MARK: - tart_set

    private func registerSet(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_set",
                description: "Set VM configuration (CPU, memory, display)",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "cpu": .init(type: "integer", description: "Number of CPU cores"),
                        "memory": .init(type: "integer", description: "Memory in MB"),
                        "display": .init(type: "string", description: "Display resolution (e.g., '1920x1080')")
                    ],
                    required: ["name"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            var args = ["set", name]
            var changes: [String] = []

            if let cpu = params?["cpu"]?.int() {
                args.append(contentsOf: ["--cpu", String(cpu)])
                changes.append("cpu=\(cpu)")
            }

            if let memory = params?["memory"]?.int() {
                args.append(contentsOf: ["--memory", String(memory)])
                changes.append("memory=\(memory)MB")
            }

            if let display = params?["display"]?.string() {
                args.append(contentsOf: ["--display", display])
                changes.append("display=\(display)")
            }

            if changes.isEmpty {
                return .failure(MCPError.custom(code: "NO_CHANGES", message: "No configuration changes specified"))
            }

            let result = try await runner.runTart(args)

            if let error = ErrorMapper.mapError(result) {
                return .failure(error)
            }

            return .success(SetResult(name: name, changes: changes))
        }
    }

    // MARK: - tart_ip

    private func registerIP(runner: ProcessRunner) {
        register(
            ToolDefinition(
                name: "tart_ip",
                description: "Get the IP address of a running VM",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "wait": .init(type: "integer", description: "Seconds to wait for IP (default: 30)", default: 30)
                    ],
                    required: ["name"]
                )
            )
        ) { [runner] params in
            guard let name = params?["name"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            var args = ["ip", name]

            if let wait = params?["wait"]?.int() {
                args.append(contentsOf: ["--wait", String(wait)])
            }

            let result = try await runner.runTart(args, timeout: 60)

            if let error = ErrorMapper.mapError(result) {
                return .failure(error)
            }

            let ip = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            return .success(IPResult(name: name, ip: ip.isEmpty ? nil : ip))
        }
    }
}

// MARK: - Result Types

struct VMListEntry: Codable {
    let Name: String
    let State: String?
    let Size: Int?
    let SizeOnDisk: Int?
    let Disk: Int?
    let Source: String?
    let Running: Bool?
}

struct ListResult: Encodable {
    let vms: [VMListEntry]
    let raw: String?
}

struct GetResult: Encodable {
    let name: String
    let config: [String: String]
    let raw: String
}

struct SetResult: Encodable {
    let name: String
    let changes: [String]
}

struct IPResult: Encodable {
    let name: String
    let ip: String?
}
