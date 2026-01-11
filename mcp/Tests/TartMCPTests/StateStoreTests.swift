import XCTest
@testable import TartMCP

final class StateStoreTests: XCTestCase {
    var tempDir: URL!
    var store: StateStore!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        store = StateStore(directory: tempDir)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    func testLoadEmptyStore() throws {
        let records = try store.load()
        XCTAssertEqual(records.count, 0)
    }

    func testSaveAndLoadRecord() throws {
        let record = VMRecord(
            name: "test-vm",
            source: "test-image:latest",
            status: .ready,
            ttlSeconds: 3600,
            owner: "test-agent"
        )

        try store.upsert(record)

        let loaded = try store.load()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].name, "test-vm")
        XCTAssertEqual(loaded[0].source, "test-image:latest")
        XCTAssertEqual(loaded[0].status, .ready)
        XCTAssertEqual(loaded[0].owner, "test-agent")
    }

    func testGetByName() throws {
        let record = VMRecord(name: "lookup-test", source: "img", status: .ready)
        try store.upsert(record)

        let found = try store.getByName("lookup-test")
        XCTAssertNotNil(found)
        XCTAssertEqual(found?.name, "lookup-test")

        let notFound = try store.getByName("nonexistent")
        XCTAssertNil(notFound)
    }

    func testRemoveRecord() throws {
        let record = VMRecord(name: "to-delete", source: "img", status: .ready)
        try store.upsert(record)

        XCTAssertEqual(try store.load().count, 1)

        try store.remove(id: record.id)

        XCTAssertEqual(try store.load().count, 0)
    }

    func testUpdateStatus() throws {
        let record = VMRecord(name: "status-test", source: "img", status: .creating)
        try store.upsert(record)

        try store.updateStatus(id: record.id, status: .running)

        let updated = try store.get(id: record.id)
        XCTAssertEqual(updated?.status, .running)
    }

    func testIsNameInUse() throws {
        let record = VMRecord(name: "used-name", source: "img", status: .ready)
        try store.upsert(record)

        XCTAssertTrue(try store.isNameInUse("used-name"))
        XCTAssertFalse(try store.isNameInUse("unused-name"))
    }

    func testExpiredRecords() throws {
        // Create a record that's already expired
        var expired = VMRecord(name: "expired", source: "img", status: .ready, ttlSeconds: 1)
        expired.lastAccessedAt = Date().addingTimeInterval(-10) // 10 seconds ago
        try store.upsert(expired)

        // Create a record that's not expired
        let notExpired = VMRecord(name: "not-expired", source: "img", status: .ready, ttlSeconds: 3600)
        try store.upsert(notExpired)

        let expiredList = try store.getExpired()
        XCTAssertEqual(expiredList.count, 1)
        XCTAssertEqual(expiredList[0].name, "expired")
    }
}

final class NameAllocatorTests: XCTestCase {
    var tempDir: URL!
    var store: StateStore!
    var allocator: NameAllocator!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        store = StateStore(directory: tempDir)
        allocator = NameAllocator(store: store, prefix: "test")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    func testAllocateUniqueName() throws {
        let name1 = try allocator.allocate()
        let name2 = try allocator.allocate()

        XCTAssertTrue(name1.hasPrefix("test-"))
        XCTAssertTrue(name2.hasPrefix("test-"))
        XCTAssertNotEqual(name1, name2)
    }

    func testAllocateWithHint() throws {
        let name = try allocator.allocate(hint: "myvm")

        XCTAssertEqual(name, "test-myvm")
    }

    func testAllocateWithHintCollision() throws {
        // Create a VM with the base name
        let record = VMRecord(name: "test-myvm", source: "img", status: .ready)
        try store.upsert(record)

        // Allocate should add a suffix
        let name = try allocator.allocate(hint: "myvm")

        XCTAssertTrue(name.hasPrefix("test-myvm-"))
        XCTAssertNotEqual(name, "test-myvm")
    }

    func testAllocateForAgent() throws {
        let name = try allocator.allocateForAgent(agentId: "Claude-kun")

        XCTAssertEqual(name, "test-claude-kun")
    }
}
