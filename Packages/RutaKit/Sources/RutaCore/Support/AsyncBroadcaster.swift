import Synchronization

/// Sends each value to any number of listeners, each with its own `AsyncStream`.
///
/// `AsyncStream` supports exactly one consumer. Event sources use this type so
/// that several features (marked windows, drag-to-snap, the menu) can listen to
/// the same events independently.
///
/// Call ``yield(_:)`` from one serial context, such as the main run loop, so
/// every listener sees events in the same order.
public final class AsyncBroadcaster<Element: Sendable>: Sendable {
    private struct State {
        var continuations: [UInt64: AsyncStream<Element>.Continuation] = [:]
        var nextID: UInt64 = 0
        var isFinished = false
    }

    private let state = Mutex(State())
    private let bufferingPolicy: AsyncStream<Element>.Continuation.BufferingPolicy

    /// - Parameter bufferingPolicy: What each listener's stream keeps when the
    ///   listener falls behind. The default keeps the newest 256 values.
    public init(bufferingPolicy: AsyncStream<Element>.Continuation.BufferingPolicy = .bufferingNewest(256)) {
        self.bufferingPolicy = bufferingPolicy
    }

    /// A new stream that receives every value yielded from now on.
    ///
    /// The stream ends when ``finish()`` is called, or stops receiving values
    /// once its consuming task is cancelled.
    public func stream() -> AsyncStream<Element> {
        let (stream, continuation) = AsyncStream.makeStream(of: Element.self, bufferingPolicy: bufferingPolicy)
        let id = state.withLock { state in
            defer { state.nextID &+= 1 }
            return state.nextID
        }
        // Set before registering, so a stream cancelled right away still unregisters.
        continuation.onTermination = { [weak self] _ in
            self?.remove(id)
        }
        let accepted = state.withLock { state in
            guard !state.isFinished else { return false }
            state.continuations[id] = continuation
            return true
        }
        if !accepted {
            continuation.finish()
        }
        return stream
    }

    /// Sends `element` to every current listener.
    public func yield(_ element: Element) {
        state.withLock { state in
            for (id, continuation) in state.continuations {
                if case .terminated = continuation.yield(element) {
                    state.continuations[id] = nil
                }
            }
        }
    }

    /// Ends every stream. Streams created afterwards end immediately.
    public func finish() {
        let continuations = state.withLock { state in
            state.isFinished = true
            defer { state.continuations.removeAll() }
            return Array(state.continuations.values)
        }
        // Outside the lock: finishing runs `onTermination`, which takes the lock.
        for continuation in continuations {
            continuation.finish()
        }
    }

    /// How many streams are listening. For tests and diagnostics.
    public var listenerCount: Int {
        state.withLock { $0.continuations.count }
    }

    private func remove(_ id: UInt64) {
        state.withLock { state in
            _ = state.continuations.removeValue(forKey: id)
        }
    }
}
