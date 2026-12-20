import RutaCore
import Synchronization

/// A ``SystemEventSource`` the test drives by hand.
nonisolated final class FakeEventSource: SystemEventSource {
    private let broadcaster = AsyncBroadcaster<SystemEvent>()

    func events() -> AsyncStream<SystemEvent> {
        broadcaster.stream()
    }

    /// Delivers `event` to every stream.
    func send(_ event: SystemEvent) {
        broadcaster.yield(event)
    }
}

/// An ``AccessibilityAuthorizing`` whose access level the test sets.
///
/// Like the real monitor, each ``accessChanges()`` stream yields the current
/// level first, then every change, and each
/// ``settingsChangesThatMissedRuta()`` stream yields what
/// ``missSettingsChange()`` reports from then on.
nonisolated final class FakePermissions: AccessibilityAuthorizing {
    private struct State {
        var access: AccessibilityAccess
        var requestCount = 0
        var listeners: [AsyncStream<AccessibilityAccess>.Continuation] = []
        var missListeners: [AsyncStream<AccessibilityAccess>.Continuation] = []
    }

    private let state: Mutex<State>

    init(access: AccessibilityAccess) {
        state = Mutex(State(access: access))
    }

    var access: AccessibilityAccess {
        state.withLock { $0.access }
    }

    /// How many times ``requestAccess()`` was called.
    var requestCount: Int {
        state.withLock { $0.requestCount }
    }

    func accessChanges() -> AsyncStream<AccessibilityAccess> {
        let (stream, continuation) = AsyncStream.makeStream(of: AccessibilityAccess.self)
        state.withLock { state in
            continuation.yield(state.access)
            state.listeners.append(continuation)
        }
        return stream
    }

    func settingsChangesThatMissedRuta() -> AsyncStream<AccessibilityAccess> {
        let (stream, continuation) = AsyncStream.makeStream(of: AccessibilityAccess.self)
        state.withLock { $0.missListeners.append(continuation) }
        return stream
    }

    func requestAccess() {
        state.withLock { $0.requestCount += 1 }
    }

    /// Reports a settings change that left Ruta's level as it was, as when
    /// the user allows a different app in System Settings.
    ///
    /// - Parameter reportedAccess: The level the report carries; Ruta's
    ///   current one unless a test needs a report that's out of date.
    func missSettingsChange(reporting reportedAccess: AccessibilityAccess? = nil) {
        state.withLock { state in
            for listener in state.missListeners {
                listener.yield(reportedAccess ?? state.access)
            }
        }
    }

    /// Changes the access level, as the user would in System Settings.
    func change(to access: AccessibilityAccess) {
        state.withLock { state in
            state.access = access
            for listener in state.listeners {
                listener.yield(access)
            }
        }
    }
}

/// A ``ConfigStoring`` held in memory.
///
/// Saves can be held mid-write (``holdSaves()``), so a test can act while
/// one is in progress.
nonisolated final class FakeConfigStore: ConfigStoring {
    /// What ``load()`` throws for a corrupt file.
    struct CorruptFile: Error {}

    private struct State {
        var stored: RutaConfig?
        var isCorrupt: Bool
        var saved: [RutaConfig] = []
        var isHoldingSaves = false
        var heldSaves: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>
    private let externalEdits = AsyncBroadcaster<RutaConfig>()
    private let savesStarted = AsyncBroadcaster<RutaConfig>()
    private let savesMade = AsyncBroadcaster<RutaConfig>()

    /// A store holding `stored` (nil: no file yet), or a corrupt file.
    init(stored: RutaConfig? = nil, isCorrupt: Bool = false) {
        state = Mutex(State(stored: stored, isCorrupt: isCorrupt))
    }

    /// Every config saved so far, in order.
    var saved: [RutaConfig] {
        state.withLock { $0.saved }
    }

    /// The config the store holds now: what was last saved or edited.
    var stored: RutaConfig? {
        state.withLock { $0.stored }
    }

    /// A stream of every config saved from now on.
    func saves() -> AsyncStream<RutaConfig> {
        savesMade.stream()
    }

    /// A stream of every config whose save starts from now on, before it's
    /// held.
    func saveStarts() -> AsyncStream<RutaConfig> {
        savesStarted.stream()
    }

    /// From now on, every save waits before writing until ``releaseSaves()``.
    func holdSaves() {
        state.withLock { $0.isHoldingSaves = true }
    }

    /// Lets every waiting save write, and stops holding new ones.
    func releaseSaves() {
        let held = state.withLock { state in
            state.isHoldingSaves = false
            defer { state.heldSaves = [] }
            return state.heldSaves
        }
        for save in held {
            save.resume()
        }
    }

    /// Simulates someone editing the file by hand.
    func editExternally(_ config: RutaConfig) {
        state.withLock { $0.stored = config }
        externalEdits.yield(config)
    }

    func load() async throws -> RutaConfig {
        let (stored, isCorrupt) = state.withLock { ($0.stored, $0.isCorrupt) }
        if isCorrupt { throw CorruptFile() }
        return stored ?? .default
    }

    func save(_ config: RutaConfig) async throws {
        savesStarted.yield(config)
        await withCheckedContinuation { continuation in
            let isHolding = state.withLock { state in
                if state.isHoldingSaves { state.heldSaves.append(continuation) }
                return state.isHoldingSaves
            }
            if !isHolding { continuation.resume() }
        }
        state.withLock { state in
            state.stored = config
            state.isCorrupt = false
            state.saved.append(config)
        }
        savesMade.yield(config)
    }

    func externalChanges() -> AsyncStream<RutaConfig> {
        externalEdits.stream()
    }
}
