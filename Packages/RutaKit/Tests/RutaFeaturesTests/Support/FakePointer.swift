import CoreGraphics
import Observation
import RutaCore

/// A ``MouseEventSource`` the test drives by hand.
///
/// Like the real monitor, it counts the streams being consumed, and a stream
/// stops counting once its consumer is cancelled. The count is observable,
/// so a test can wait for the watching to stop.
///
/// Main-actor isolated, as the real one is. Said explicitly because a type
/// that conforms to a `Sendable` protocol doesn't take the target's default
/// isolation.
@MainActor
@Observable
final class FakeMouse: MouseEventSource {
    /// How many streams are being consumed: the real monitor watches the
    /// mouse exactly while this is above zero.
    private(set) var listenerCount = 0

    @ObservationIgnored private var listeners: [Int: AsyncStream<MouseEvent>.Continuation] = [:]
    @ObservationIgnored private var nextID = 0

    func events() -> AsyncStream<MouseEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: MouseEvent.self)
        let id = nextID
        nextID += 1
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.remove(id) }
        }
        listeners[id] = continuation
        listenerCount = listeners.count
        return stream
    }

    /// Delivers `event` to every stream.
    func send(_ event: MouseEvent) {
        for listener in listeners.values {
            listener.yield(event)
        }
    }

    private func remove(_ id: Int) {
        listeners[id] = nil
        listenerCount = listeners.count
    }
}

/// A ``WindowHitTesting`` that answers every press with the window the test
/// set, and remembers where it was asked. Main-actor isolated, like
/// ``FakeMouse``.
@MainActor
final class FakeWindowHits: WindowHitTesting {
    /// The window every press lands on; nil for none.
    var window: WindowHit?
    /// Every point asked about, in order.
    private(set) var points: [CGPoint] = []

    init(window: WindowHit?) {
        self.window = window
    }

    func window(at point: CGPoint) -> WindowHit? {
        points.append(point)
        return window
    }
}
