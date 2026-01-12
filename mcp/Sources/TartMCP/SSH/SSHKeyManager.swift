import Foundation

/// Manages SSH keys for VM access
/// Note: Sendable because the only stored state is the immutable keysDirectory URL.
/// File operations are inherently process-safe via the filesystem.
final class SSHKeyManager: Sendable {
    private let keysDirectory: URL

    /// Default SSH keys directory
    static var defaultDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("tart-mcp/ssh", isDirectory: true)
    }

    init(directory: URL? = nil) {
        self.keysDirectory = directory ?? Self.defaultDirectory

        // Ensure directory exists with restricted permissions
        try? FileManager.default.createDirectory(at: keysDirectory, withIntermediateDirectories: true)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: keysDirectory.path)
    }

    /// Path to private key for a VM
    func privateKeyPath(for vmName: String) -> URL {
        keysDirectory.appendingPathComponent("\(vmName)_ed25519")
    }

    /// Path to public key for a VM
    func publicKeyPath(for vmName: String) -> URL {
        keysDirectory.appendingPathComponent("\(vmName)_ed25519.pub")
    }

    /// Check if keys exist for a VM
    func hasKeys(for vmName: String) -> Bool {
        FileManager.default.fileExists(atPath: privateKeyPath(for: vmName).path) &&
        FileManager.default.fileExists(atPath: publicKeyPath(for: vmName).path)
    }

    /// Generate SSH keypair for a VM
    func generateKeys(for vmName: String) throws {
        let privatePath = privateKeyPath(for: vmName)
        let publicPath = publicKeyPath(for: vmName)

        // Remove existing keys if any
        try? FileManager.default.removeItem(at: privatePath)
        try? FileManager.default.removeItem(at: publicPath)

        // Generate new keypair using ssh-keygen
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-keygen")
        process.arguments = [
            "-t", "ed25519",
            "-f", privatePath.path,
            "-N", "", // Empty passphrase
            "-C", "tart-mcp-\(vmName)"
        ]

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            throw SSHError.keyGenerationFailed
        }

        // Set correct permissions
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: privatePath.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: publicPath.path)
    }

    /// Get public key content
    func publicKey(for vmName: String) throws -> String {
        let path = publicKeyPath(for: vmName)
        return try String(contentsOf: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Delete keys for a VM
    func deleteKeys(for vmName: String) {
        try? FileManager.default.removeItem(at: privateKeyPath(for: vmName))
        try? FileManager.default.removeItem(at: publicKeyPath(for: vmName))
    }

    /// Get SSH options for connecting to a VM
    func sshOptions(for vmName: String) -> [String] {
        [
            "-o", "StrictHostKeyChecking=no",
            "-o", "UserKnownHostsFile=/dev/null",
            "-o", "LogLevel=ERROR",
            "-i", privateKeyPath(for: vmName).path
        ]
    }
}

/// SSH-related errors
enum SSHError: Error {
    case keyGenerationFailed
    case connectionFailed
    case authenticationFailed
    case commandFailed
}
