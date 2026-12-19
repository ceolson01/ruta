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
/// Like the real monitor, each stream yields the current level first, then
/// every change.
nonisolated final class FakePermissions: AccessibilityAuthorizing {
    private struct State {
        var access: AccessibilityAccess
        var requestCount = 0
        var listeners: [AsyncStream<AccessibilityAccess>.Continuation] = []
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

    func requestAccess() {
        state.withLock { $0.requestCount += 1 }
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
nonisolated final class FakeConfigStore: ConfigStoring {
    /// What ``load()`` throws for a corrupt file.
    struct CorruptFile: Error {}

    private struct State {
        var stored: RutaConfig?
        var isCorrupt: Bool
        var saved: [RutaConfig] = []
    }

    private let state: Mutex<State>
    private let externalEdits = AsyncBroadcaster<RutaConfig>()
    private let savesMade = AsyncBroadcaster<RutaConfig>()

    /// A store holding `stored` (nil: no file yet), or a corrupt file.
    init(stored: RutaConfig? = nil, isCorrupt: Bool = false) {
        state = Mutex(State(stored: stored, isCorrupt: isCorrupt))
    }

    /// Every config saved so far, in order.
    var saved: [RutaConfig] {
        state.withLock { $0.saved }
    }

    /// A stream of every config saved from now on.
    func saves() -> AsyncStream<RutaConfig> {
        savesMade.stream()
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
