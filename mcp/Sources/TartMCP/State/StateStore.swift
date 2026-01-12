import Foundation

/// File-based state store with locking
/// Note: Marked @unchecked Sendable because thread safety is guaranteed by flock-based file locking.
/// All operations that access state go through withLock() which acquires an exclusive lock.
final class StateStore: @unchecked Sendable {
    private let stateFilePath: URL
    private let lockFilePath: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    /// Default state directory
    static var defaultDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("tart-mcp", isDirectory: true)
    }

    init(directory: URL? = nil) {
        let dir = directory ?? Self.defaultDirectory

        // Ensure directory exists
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        self.stateFilePath = dir.appendingPathComponent("state.json")
        self.lockFilePath = dir.appendingPathComponent("state.lock")

        // Ensure lock file exists
        if !FileManager.default.fileExists(atPath: lockFilePath.path) {
            FileManager.default.createFile(atPath: lockFilePath.path, contents: nil)
        }

        self.encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        self.decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    /// Load all VM records
    func load() throws -> [VMRecord] {
        return try withLock {
            guard FileManager.default.fileExists(atPath: stateFilePath.path) else {
                return []
            }

            let data = try Data(contentsOf: stateFilePath)
            let state = try decoder.decode(StateFile.self, from: data)
            return state.vms
        }
    }

    /// Save all VM records
    func save(_ records: [VMRecord]) throws {
        try withLock {
            let state = StateFile(version: 1, vms: records, updatedAt: Date())
            let data = try encoder.encode(state)
            try data.write(to: stateFilePath)
        }
    }

    /// Get a specific VM by ID
    func get(id: String) throws -> VMRecord? {
        let records = try load()
        return records.first { $0.id == id }
    }

    /// Get a specific VM by name
    func getByName(_ name: String) throws -> VMRecord? {
        let records = try load()
        return records.first { $0.name == name }
    }

    /// Add or update a VM record
    func upsert(_ record: VMRecord) throws {
        var records = try load()

        if let index = records.firstIndex(where: { $0.id == record.id }) {
            records[index] = record
        } else {
            records.append(record)
        }

        try save(records)
    }

    /// Remove a VM record by ID
    func remove(id: String) throws {
        var records = try load()
        records.removeAll { $0.id == id }
        try save(records)
    }

    /// Remove a VM record by name
    func removeByName(_ name: String) throws {
        var records = try load()
        records.removeAll { $0.name == name }
        try save(records)
    }

    /// Get all expired VMs
    func getExpired() throws -> [VMRecord] {
        let records = try load()
        return records.filter { $0.isExpired }
    }

    /// Update a VM's status
    func updateStatus(id: String, status: VMStatus) throws {
        var records = try load()

        if let index = records.firstIndex(where: { $0.id == id }) {
            records[index].status = status
            records[index].touch()
            try save(records)
        }
    }

    /// Check if a name is already in use
    func isNameInUse(_ name: String) throws -> Bool {
        let records = try load()
        return records.contains { $0.name == name && $0.status != .deleted }
    }

    // MARK: - File Locking

    private func withLock<T>(_ operation: () throws -> T) throws -> T {
        let lockFile = try FileHandle(forWritingTo: lockFilePath)
        defer {
            try? lockFile.close()
        }

        // Acquire exclusive lock
        let fd = lockFile.fileDescriptor
        if flock(fd, LOCK_EX) != 0 {
            throw StateStoreError.lockFailed
        }

        defer {
            flock(fd, LOCK_UN)
        }

        return try operation()
    }

    /// Ensure lock file exists
    private func ensureLockFile() {
        if !FileManager.default.fileExists(atPath: lockFilePath.path) {
            FileManager.default.createFile(atPath: lockFilePath.path, contents: nil)
        }
    }
}

/// State file format
private struct StateFile: Codable {
    let version: Int
    let vms: [VMRecord]
    let updatedAt: Date
}

/// State store errors
enum StateStoreError: Error {
    case lockFailed
    case loadFailed
    case saveFailed
}
