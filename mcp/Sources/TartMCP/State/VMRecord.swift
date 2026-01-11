import Foundation

/// Status of a managed VM
enum VMStatus: String, Codable {
    case creating
    case ready
    case running
    case stopping
    case stopped
    case deleting
    case deleted
    case failed
}

/// Record of a managed VM
struct VMRecord: Codable, Identifiable {
    /// Unique identifier for this VM
    let id: String

    /// VM name (as known to tart)
    let name: String

    /// Source image this VM was cloned from
    let source: String

    /// Current status
    var status: VMStatus

    /// When this VM was created
    let createdAt: Date

    /// When this VM was last accessed
    var lastAccessedAt: Date

    /// Time-to-live in seconds (0 = no expiry)
    var ttlSeconds: Int

    /// Agent/owner identifier
    let owner: String?

    /// Shared directories mounted on this VM
    var sharedDirs: [SharedDir]

    /// Whether the VM is currently running
    var isRunning: Bool {
        status == .running
    }

    /// Whether the VM has expired based on TTL
    var isExpired: Bool {
        guard ttlSeconds > 0 else { return false }
        let expiryDate = lastAccessedAt.addingTimeInterval(TimeInterval(ttlSeconds))
        return Date() > expiryDate
    }

    /// Create a new VM record
    init(
        id: String = UUID().uuidString,
        name: String,
        source: String,
        status: VMStatus = .creating,
        createdAt: Date = Date(),
        lastAccessedAt: Date = Date(),
        ttlSeconds: Int = 3600,
        owner: String? = nil,
        sharedDirs: [SharedDir] = []
    ) {
        self.id = id
        self.name = name
        self.source = source
        self.status = status
        self.createdAt = createdAt
        self.lastAccessedAt = lastAccessedAt
        self.ttlSeconds = ttlSeconds
        self.owner = owner
        self.sharedDirs = sharedDirs
    }

    /// Update last accessed time to now
    mutating func touch() {
        lastAccessedAt = Date()
    }
}

/// Shared directory configuration
struct SharedDir: Codable {
    /// Name visible inside VM
    let name: String

    /// Host path
    let hostPath: String

    /// Whether this is read-only
    let readOnly: Bool

    init(name: String, hostPath: String, readOnly: Bool = false) {
        self.name = name
        self.hostPath = hostPath
        self.readOnly = readOnly
    }

    /// Format for tart --dir flag
    var tartDirArg: String {
        readOnly ? "\(name):\(hostPath):ro" : "\(name):\(hostPath)"
    }
}
