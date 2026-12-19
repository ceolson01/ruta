import Observation
import RutaCore

/// The windows the user marked by hand, in the order they were marked, for
/// ``TileScope/marked``.
///
/// Observable, so the menu can show the count and update it the moment it
/// changes. A window that closes is removed as soon as the
/// ``SystemEventSource`` reports it destroyed (the source reports every
/// window of an app that quits, too), so the count never includes windows
/// that are gone. That's the one piece of window state Ruta keeps between
/// commands, and it's kept current by events, never by re-checking.
///
/// ## Lifecycle
/// Call ``start()`` once at launch to follow the events and ``stop()`` when
/// done; both are idempotent. Marks can be toggled without starting, but
/// then closed windows aren't removed.
@Observable
public final class MarkedWindows {
    /// The marked windows, in the order they were marked. No repeats.
    public private(set) var ids: [WindowID] = []

    @ObservationIgnored private let events: any SystemEventSource
    /// Consumes ``events`` while started; nil otherwise.
    @ObservationIgnored private var listener: Task<Void, Never>?

    /// Marks that follow `events` once started.
    ///
    /// - Parameter events: Reports destroyed windows. Any source works; each
    ///   call to `events()` is an independent stream.
    public init(events: any SystemEventSource) {
        self.events = events
    }

    /// Stops listening, so a released instance leaves no task behind.
    isolated deinit {
        listener?.cancel()
    }

    /// How many windows are marked.
    public var count: Int { ids.count }

    /// Whether `id` is marked.
    public func contains(_ id: WindowID) -> Bool {
        ids.contains(id)
    }

    /// Marks `id`, or unmarks it if it's already marked.
    ///
    /// - Returns: Whether `id` is marked now.
    @discardableResult
    public func toggle(_ id: WindowID) -> Bool {
        if let index = ids.firstIndex(of: id) {
            ids.remove(at: index)
            return false
        }
        ids.append(id)
        return true
    }

    /// Unmarks every window.
    public func clear() {
        ids.removeAll()
    }

    /// Starts removing windows when they're destroyed. Does nothing if
    /// already started.
    public func start() {
        guard listener == nil else { return }
        // Subscribe now rather than inside the task, so no event that
        // happens after start() returns can be missed.
        let stream = events.events()
        listener = Task { [weak self] in
            for await event in stream {
                // stop() cancels this task, but an event already buffered
                // would still be delivered. A stopped instance ignores it.
                guard !Task.isCancelled else { return }
                if case .windowDestroyed(let id) = event {
                    self?.forget(id)
                }
            }
        }
    }

    /// Stops following events. Marks stay as they are.
    public func stop() {
        listener?.cancel()
        listener = nil
    }

    /// Removes `id` if it's marked. Checked first so that the many windows
    /// that close without being marked don't notify observers.
    private func forget(_ id: WindowID) {
        guard let index = ids.firstIndex(of: id) else { return }
        ids.remove(at: index)
    }
}
