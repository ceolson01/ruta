import RutaCore
import Synchronization

/// A ``LoginItemManaging`` held in memory, standing in for the system's
/// login items.
///
/// Registering and unregistering move the status as the system would,
/// unless the test scripts an error or a different outcome. They can also
/// be held mid-call (``holdChanges()``), so a test can act while a change
/// is in progress. ``change(to:)`` plays the user changing it in System
/// Settings.
nonisolated final class FakeLoginItem: LoginItemManaging {
    private struct State {
        var status: LoginItemStatus
        /// What the next register or unregister throws, if anything. The
        /// status then stays as it was.
        var nextError: LoginItemError?
        /// The status a successful register leaves.
        var statusAfterRegister = LoginItemStatus.enabled
        var registerCount = 0
        var unregisterCount = 0
        var settingsOpenCount = 0
        var isHoldingChanges = false
        var heldChanges: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>

    init(status: LoginItemStatus) {
        state = Mutex(State(status: status))
    }

    var status: LoginItemStatus {
        state.withLock { $0.status }
    }

    /// How many times Ruta was registered.
    var registerCount: Int { state.withLock { $0.registerCount } }
    /// How many times Ruta was unregistered.
    var unregisterCount: Int { state.withLock { $0.unregisterCount } }
    /// How many times System Settings was opened at Login Items.
    var settingsOpenCount: Int { state.withLock { $0.settingsOpenCount } }

    /// Makes the next register or unregister throw `error` and leave the
    /// status as it is.
    func failNextChange(with error: LoginItemError) {
        state.withLock { $0.nextError = error }
    }

    /// Makes a successful register leave `status`: `.requiresApproval` when
    /// the user turned Ruta off in System Settings before, say.
    func registerLeaves(_ status: LoginItemStatus) {
        state.withLock { $0.statusAfterRegister = status }
    }

    /// Changes the status, as the user would in System Settings.
    func change(to status: LoginItemStatus) {
        state.withLock { $0.status = status }
    }

    /// From now on, every register and unregister waits before changing
    /// anything until ``releaseChanges()``.
    func holdChanges() {
        state.withLock { $0.isHoldingChanges = true }
    }

    /// Lets every waiting change finish, and stops holding new ones.
    func releaseChanges() {
        let held = state.withLock { state in
            state.isHoldingChanges = false
            defer { state.heldChanges = [] }
            return state.heldChanges
        }
        for change in held {
            change.resume()
        }
    }

    func register() async throws(LoginItemError) {
        try await carryOut(counting: \.registerCount) { $0.status = $0.statusAfterRegister }
    }

    func unregister() async throws(LoginItemError) {
        try await carryOut(counting: \.unregisterCount) { $0.status = .notRegistered }
    }

    func openLoginItemsSettings() {
        state.withLock { $0.settingsOpenCount += 1 }
    }

    /// Counts the call, waits while changes are held, then makes `change`,
    /// unless an error is scripted, in which case it throws that instead.
    private func carryOut(
        counting count: WritableKeyPath<State, Int>, _ change: (inout State) -> Void
    ) async throws(LoginItemError) {
        state.withLock { $0[keyPath: count] += 1 }
        await withCheckedContinuation { continuation in
            let isHolding = state.withLock { state in
                if state.isHoldingChanges { state.heldChanges.append(continuation) }
                return state.isHoldingChanges
            }
            if !isHolding { continuation.resume() }
        }
        let error = state.withLock { state -> LoginItemError? in
            defer { state.nextError = nil }
            if state.nextError == nil { change(&state) }
            return state.nextError
        }
        if let error { throw error }
    }
}
