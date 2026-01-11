import Foundation

/// Cleans up expired VMs based on TTL
final class TTLReaper {
    private let store: StateStore
    private let runner: ProcessRunner
    private var isRunning = false
    private var task: Task<Void, Never>?

    init(store: StateStore, runner: ProcessRunner) {
        self.store = store
        self.runner = runner
    }

    /// Start the reaper with given interval
    func start(intervalSeconds: Int = 60) {
        guard !isRunning else { return }
        isRunning = true

        task = Task { [weak self] in
            while self?.isRunning == true {
                await self?.reap()
                try? await Task.sleep(nanoseconds: UInt64(intervalSeconds) * 1_000_000_000)
            }
        }
    }

    /// Stop the reaper
    func stop() {
        isRunning = false
        task?.cancel()
        task = nil
    }

    /// Run one reap cycle
    func reap() async {
        do {
            let expired = try store.getExpired()

            for vm in expired {
                await cleanupVM(vm)
            }
        } catch {
            // Log error but don't crash
            FileHandle.standardError.write("TTLReaper error: \(error)\n".data(using: .utf8)!)
        }
    }

    /// Clean up a single expired VM
    private func cleanupVM(_ vm: VMRecord) async {
        // Update status to deleting
        try? store.updateStatus(id: vm.id, status: .deleting)

        // Stop if running
        if vm.status == .running {
            _ = try? await runner.runTart(["stop", vm.name, "--timeout", "10"])
        }

        // Delete the VM
        let result = try? await runner.runTart(["delete", vm.name])

        if result?.succeeded == true {
            // Remove from state
            try? store.remove(id: vm.id)
        } else {
            // Mark as failed
            try? store.updateStatus(id: vm.id, status: .failed)
        }
    }

    /// Force cleanup of a specific VM by name
    func forceCleanup(name: String) async throws {
        guard let vm = try store.getByName(name) else {
            return
        }
        await cleanupVM(vm)
    }

    /// Get all expired VMs without cleaning them
    func getExpired() throws -> [VMRecord] {
        try store.getExpired()
    }
}
