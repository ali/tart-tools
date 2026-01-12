import Foundation

/// Allocates unique VM names with prefixes
/// Note: Sendable because all stored properties are immutable and Sendable.
/// Thread safety is delegated to StateStore which uses file locking.
final class NameAllocator: Sendable {
    private let store: StateStore
    private let prefix: String

    init(store: StateStore, prefix: String = "tart-mcp") {
        self.store = store
        self.prefix = prefix
    }

    /// Generate a unique VM name
    func allocate(hint: String? = nil) throws -> String {
        // If hint is provided and available, use it
        if let hint = hint {
            let name = "\(prefix)-\(sanitize(hint))"
            if try !store.isNameInUse(name) {
                return name
            }
        }

        // Generate a unique name with random suffix
        var attempts = 0
        while attempts < 10 {
            let suffix = randomSuffix()
            let name = hint != nil
                ? "\(prefix)-\(sanitize(hint!))-\(suffix)"
                : "\(prefix)-\(suffix)"

            if try !store.isNameInUse(name) {
                return name
            }
            attempts += 1
        }

        // Fallback to UUID-based name
        let uuid = UUID().uuidString.prefix(8).lowercased()
        return "\(prefix)-\(uuid)"
    }

    /// Allocate a name for an agent workspace
    func allocateForAgent(agentId: String) throws -> String {
        let sanitized = sanitize(agentId)
        let base = "\(prefix)-\(sanitized)"

        // Try base name first
        if try !store.isNameInUse(base) {
            return base
        }

        // Add numeric suffix
        for i in 1...99 {
            let name = "\(base)-\(i)"
            if try !store.isNameInUse(name) {
                return name
            }
        }

        // Fallback
        return try allocate(hint: agentId)
    }

    /// Sanitize a string for use in VM names
    private func sanitize(_ input: String) -> String {
        // Only allow alphanumeric and hyphens
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        let sanitized = input.unicodeScalars
            .filter { allowed.contains($0) }
            .map { Character($0) }

        var result = String(sanitized).lowercased()

        // Remove leading/trailing hyphens
        while result.hasPrefix("-") {
            result.removeFirst()
        }
        while result.hasSuffix("-") {
            result.removeLast()
        }

        // Collapse multiple hyphens
        while result.contains("--") {
            result = result.replacingOccurrences(of: "--", with: "-")
        }

        // Truncate if too long
        if result.count > 30 {
            result = String(result.prefix(30))
        }

        return result.isEmpty ? "vm" : result
    }

    /// Generate a random 6-character suffix
    private func randomSuffix() -> String {
        let chars = "abcdefghijklmnopqrstuvwxyz0123456789"
        return String((0..<6).map { _ in chars.randomElement()! })
    }
}
