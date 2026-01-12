import Foundation
import SwiftMCP

/// SSH fallback tools for VMs without guest agent
extension ToolRegistry {

    /// Register all SSH tools
    func registerSSHTools(runner: ProcessRunner, keyManager: SSHKeyManager) {
        registerSSH(runner: runner, keyManager: keyManager)
        registerSCPUpload(runner: runner, keyManager: keyManager)
        registerSCPDownload(runner: runner, keyManager: keyManager)
        registerSSHTunnel(runner: runner, keyManager: keyManager)
        registerSSHSetup(runner: runner, keyManager: keyManager)
    }

    // MARK: - tart_ssh_setup

    private func registerSSHSetup(runner: ProcessRunner, keyManager: SSHKeyManager) {
        register(
            ToolDefinition(
                name: "tart_ssh_setup",
                description: "Generate SSH keys and inject public key into VM authorized_keys (requires guest agent for injection)",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "user": .init(type: "string", description: "User account (default: admin)", default: "admin")
                    ],
                    required: ["name"]
                )
            )
        ) { [runner, keyManager] params in
            guard let name = params?["name"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let user = params?["user"]?.string() ?? "admin"

            // Generate keys if needed
            if !keyManager.hasKeys(for: name) {
                do {
                    try keyManager.generateKeys(for: name)
                } catch {
                    return .failure(MCPError.custom(code: "KEY_GENERATION_FAILED", message: "Failed to generate SSH keys: \(error)"))
                }
            }

            // Get public key
            let publicKey: String
            do {
                publicKey = try keyManager.publicKey(for: name)
            } catch {
                return .failure(MCPError.custom(code: "KEY_READ_FAILED", message: "Failed to read public key"))
            }

            // Inject public key using guest agent
            let script = """
            mkdir -p ~/.ssh && chmod 700 ~/.ssh && echo '\(publicKey)' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys
            """

            let result = try await runner.runTart([
                "exec", name, "--",
                "/bin/bash", "-c", script
            ], timeout: 30)

            if !result.succeeded {
                return .failure(MCPError.custom(code: "KEY_INJECTION_FAILED", message: result.stderr))
            }

            return .success(SSHSetupResult(
                name: name,
                user: user,
                keyPath: keyManager.privateKeyPath(for: name).path
            ))
        }
    }

    // MARK: - tart_ssh

    private func registerSSH(runner: ProcessRunner, keyManager: SSHKeyManager) {
        register(
            ToolDefinition(
                name: "tart_ssh",
                description: "Execute a command via SSH (for VMs without guest agent)",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "command": .init(type: "string", description: "Command to execute"),
                        "user": .init(type: "string", description: "User account (default: admin)", default: "admin"),
                        "timeout": .init(type: "integer", description: "Timeout in seconds (default: 120)", default: 120)
                    ],
                    required: ["name", "command"]
                )
            )
        ) { [runner, keyManager] params in
            guard let name = params?["name"]?.string(),
                  let command = params?["command"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let user = params?["user"]?.string() ?? "admin"
            let timeout = params?["timeout"]?.int() ?? 120

            // Get VM IP
            let ipResult = try await runner.runTart(["ip", name, "--wait", "30"], timeout: 60)
            if !ipResult.succeeded {
                return .failure(MCPError.custom(code: "IP_NOT_FOUND", message: "Could not get VM IP: \(ipResult.stderr)"))
            }

            let ip = ipResult.stdout.trimmingCharacters(in: .whitespacesAndNewlines)

            // Build SSH command
            var sshArgs = keyManager.sshOptions(for: name)
            sshArgs.append(contentsOf: ["-o", "ConnectTimeout=10"])
            sshArgs.append("\(user)@\(ip)")
            sshArgs.append(command)

            let result = try await runner.run("/usr/bin/ssh", arguments: sshArgs, timeout: TimeInterval(timeout))

            return .success(SSHExecResult(
                name: name,
                ip: ip,
                exitCode: Int(result.exitCode),
                stdout: result.stdout,
                stderr: result.stderr,
                durationMs: result.durationMs
            ))
        }
    }

    // MARK: - tart_scp_upload

    private func registerSCPUpload(runner: ProcessRunner, keyManager: SSHKeyManager) {
        register(
            ToolDefinition(
                name: "tart_scp_upload",
                description: "Upload a file to VM via SCP",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "localPath": .init(type: "string", description: "Local file path"),
                        "remotePath": .init(type: "string", description: "Remote destination path"),
                        "user": .init(type: "string", description: "User account (default: admin)", default: "admin"),
                        "recursive": .init(type: "boolean", description: "Copy directories recursively", default: false)
                    ],
                    required: ["name", "localPath", "remotePath"]
                )
            )
        ) { [runner, keyManager] params in
            guard let name = params?["name"]?.string(),
                  let localPath = params?["localPath"]?.string(),
                  let remotePath = params?["remotePath"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let user = params?["user"]?.string() ?? "admin"
            let recursive = params?["recursive"]?.bool() ?? false

            // Get VM IP
            let ipResult = try await runner.runTart(["ip", name, "--wait", "30"], timeout: 60)
            if !ipResult.succeeded {
                return .failure(MCPError.custom(code: "IP_NOT_FOUND", message: "Could not get VM IP"))
            }

            let ip = ipResult.stdout.trimmingCharacters(in: .whitespacesAndNewlines)

            // Build SCP command
            var scpArgs = keyManager.sshOptions(for: name)
            if recursive {
                scpArgs.append("-r")
            }
            scpArgs.append(localPath)
            scpArgs.append("\(user)@\(ip):\(remotePath)")

            let result = try await runner.run("/usr/bin/scp", arguments: scpArgs, timeout: 300)

            if !result.succeeded {
                return .failure(MCPError.custom(code: "SCP_FAILED", message: result.stderr))
            }

            return .success(SCPResult(
                name: name,
                source: localPath,
                destination: "\(user)@\(ip):\(remotePath)",
                durationMs: result.durationMs
            ))
        }
    }

    // MARK: - tart_scp_download

    private func registerSCPDownload(runner: ProcessRunner, keyManager: SSHKeyManager) {
        register(
            ToolDefinition(
                name: "tart_scp_download",
                description: "Download a file from VM via SCP",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "remotePath": .init(type: "string", description: "Remote file path"),
                        "localPath": .init(type: "string", description: "Local destination path"),
                        "user": .init(type: "string", description: "User account (default: admin)", default: "admin"),
                        "recursive": .init(type: "boolean", description: "Copy directories recursively", default: false)
                    ],
                    required: ["name", "remotePath", "localPath"]
                )
            )
        ) { [runner, keyManager] params in
            guard let name = params?["name"]?.string(),
                  let remotePath = params?["remotePath"]?.string(),
                  let localPath = params?["localPath"]?.string() else {
                return .failure(MCPError.invalidParameter)
            }

            let user = params?["user"]?.string() ?? "admin"
            let recursive = params?["recursive"]?.bool() ?? false

            // Get VM IP
            let ipResult = try await runner.runTart(["ip", name, "--wait", "30"], timeout: 60)
            if !ipResult.succeeded {
                return .failure(MCPError.custom(code: "IP_NOT_FOUND", message: "Could not get VM IP"))
            }

            let ip = ipResult.stdout.trimmingCharacters(in: .whitespacesAndNewlines)

            // Build SCP command
            var scpArgs = keyManager.sshOptions(for: name)
            if recursive {
                scpArgs.append("-r")
            }
            scpArgs.append("\(user)@\(ip):\(remotePath)")
            scpArgs.append(localPath)

            let result = try await runner.run("/usr/bin/scp", arguments: scpArgs, timeout: 300)

            if !result.succeeded {
                return .failure(MCPError.custom(code: "SCP_FAILED", message: result.stderr))
            }

            return .success(SCPResult(
                name: name,
                source: "\(user)@\(ip):\(remotePath)",
                destination: localPath,
                durationMs: result.durationMs
            ))
        }
    }

    // MARK: - tart_ssh_tunnel

    private func registerSSHTunnel(runner: ProcessRunner, keyManager: SSHKeyManager) {
        register(
            ToolDefinition(
                name: "tart_ssh_tunnel",
                description: "Create an SSH tunnel for port forwarding (returns immediately, tunnel runs in background)",
                inputSchema: .init(
                    properties: [
                        "name": .init(type: "string", description: "VM name"),
                        "localPort": .init(type: "integer", description: "Local port to bind"),
                        "remotePort": .init(type: "integer", description: "Remote port to forward to"),
                        "remoteHost": .init(type: "string", description: "Remote host (default: localhost)", default: "localhost"),
                        "user": .init(type: "string", description: "User account (default: admin)", default: "admin")
                    ],
                    required: ["name", "localPort", "remotePort"]
                )
            )
        ) { [runner, keyManager] params in
            guard let name = params?["name"]?.string(),
                  let localPort = params?["localPort"]?.int(),
                  let remotePort = params?["remotePort"]?.int() else {
                return .failure(MCPError.invalidParameter)
            }

            let remoteHost = params?["remoteHost"]?.string() ?? "localhost"
            let user = params?["user"]?.string() ?? "admin"

            // Get VM IP
            let ipResult = try await runner.runTart(["ip", name, "--wait", "30"], timeout: 60)
            if !ipResult.succeeded {
                return .failure(MCPError.custom(code: "IP_NOT_FOUND", message: "Could not get VM IP"))
            }

            let ip = ipResult.stdout.trimmingCharacters(in: .whitespacesAndNewlines)

            // Build SSH tunnel command (runs in background with -f -N)
            var sshArgs = keyManager.sshOptions(for: name)
            sshArgs.append(contentsOf: [
                "-f", "-N",
                "-L", "\(localPort):\(remoteHost):\(remotePort)",
                "\(user)@\(ip)"
            ])

            let result = try await runner.run("/usr/bin/ssh", arguments: sshArgs, timeout: 30)

            if !result.succeeded {
                return .failure(MCPError.custom(code: "TUNNEL_FAILED", message: result.stderr))
            }

            return .success(SSHTunnelResult(
                name: name,
                localPort: localPort,
                remoteHost: remoteHost,
                remotePort: remotePort
            ))
        }
    }
}

// MARK: - Result Types

struct SSHSetupResult: Encodable {
    let name: String
    let user: String
    let keyPath: String
}

struct SSHExecResult: Encodable {
    let name: String
    let ip: String
    let exitCode: Int
    let stdout: String
    let stderr: String
    let durationMs: Int
}

struct SCPResult: Encodable {
    let name: String
    let source: String
    let destination: String
    let durationMs: Int
}

struct SSHTunnelResult: Encodable {
    let name: String
    let localPort: Int
    let remoteHost: String
    let remotePort: Int
}
