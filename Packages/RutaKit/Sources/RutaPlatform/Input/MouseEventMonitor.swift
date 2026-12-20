import AppKit
import RutaCore
import os

private let logger = Logger.ruta(.input)

/// Ruta's ``MouseEventSource``: the left mouse button in other apps, from an
/// AppKit global event monitor.
///
/// ## Why a global event monitor, not an event tap
/// `NSEvent.addGlobalMonitorForEvents(matching:handler:)` rather than a
/// listen-only `CGEventTap`, for four reasons:
/// - **No new permission.** Watching mouse events this way needs none, so
///   macOS shows no prompt. Ruta already has Accessibility for moving
///   windows; it doesn't need it for this. An event tap risks a prompt for
///   Input Monitoring, which tells the user Ruta wants to watch their
///   keyboard, the one thing Ruta promises never to do.
/// - **It can only watch.** The monitor gets a copy of each event after
///   macOS sent it to its app. It can't delay, change or swallow a click,
///   even through a bug, where a tap that's slow to answer stalls every
///   click on the Mac until macOS disables it.
/// - **The main thread.** AppKit calls the handler on the main thread, where
///   drag-to-snap runs. A tap needs its own run loop source and its own
///   handling for being switched off by the system.
/// - **Other apps only.** It never sees events in Ruta's own windows, which
///   drag-to-snap leaves alone anyway.
///
/// ## Mouse only
/// ``watchedEvents`` names the left button's three events and nothing else.
/// It must never include a key event: Ruta never watches typing (see the
/// privacy promise in CLAUDE.md). Accessibility access is all a keyboard
/// monitor needs, and Ruta has it, so such a mistake would quietly work
/// rather than fail.
///
/// ## Only while needed
/// The AppKit monitor exists only while at least one ``events()`` stream is
/// being consumed: the first stream installs it and the end of the last one
/// removes it. So when drag-to-snap stops listening (Snap Areas turned off,
/// Accessibility revoked), Ruta stops watching the mouse altogether.
@MainActor
public final class MouseEventMonitor: MouseEventSource {
    /// The events watched: the left button going down, moving while down,
    /// and coming up. Never a keyboard event.
    nonisolated static let watchedEvents: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]

    /// Every stream being consumed, by an ID for removing it.
    private var listeners: [UInt64: AsyncStream<MouseEvent>.Continuation] = [:]
    private var nextListenerID: UInt64 = 0
    /// AppKit's token for the installed monitor; nil while not watching.
    /// `Any` because that's what AppKit returns.
    private var monitor: Any?

    /// A monitor that watches nothing until the first ``events()`` stream.
    public init() {}

    /// Removes the AppKit monitor and ends every stream.
    isolated deinit {
        removeMonitor()
        for listener in listeners.values {
            listener.finish()
        }
    }

    /// A new stream of the left button's events in other apps.
    ///
    /// Unbounded, so a press or release is never dropped. The stream is
    /// filled and drained on the main thread, so it only ever holds the
    /// events that arrive while its consumer handles one.
    public func events() -> AsyncStream<MouseEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: MouseEvent.self, bufferingPolicy: .unbounded)
        let id = nextListenerID
        nextListenerID &+= 1
        // Called on whichever thread ends the stream, so it hops back here.
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.removeListener(id) }
        }
        listeners[id] = continuation
        installMonitorIfNeeded()
        return stream
    }

    // MARK: Monitor

    private func installMonitorIfNeeded() {
        guard monitor == nil else { return }
        // AppKit calls a global monitor on the main thread, so the handler
        // may assume the main actor.
        monitor = NSEvent.addGlobalMonitorForEvents(matching: Self.watchedEvents) { [weak self] event in
            MainActor.assumeIsolated {
                self?.forward(event)
            }
        }
        logger.info("Watching the left mouse button")
    }

    private func removeListener(_ id: UInt64) {
        listeners[id] = nil
        if listeners.isEmpty {
            removeMonitor()
        }
    }

    private func removeMonitor() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        logger.info("Stopped watching the left mouse button")
    }

    /// Passes `event` to every stream, at the point where it happened.
    private func forward(_ event: NSEvent) {
        guard let location = Self.location(of: event), let mouseEvent = MouseEvent(event.type, at: location) else {
            return
        }
        for listener in listeners.values {
            listener.yield(mouseEvent)
        }
    }

    /// Where `event` happened, in global display coordinates.
    ///
    /// ## The event's own position, not the pointer's
    /// AppKit hands a global monitor its copy of each event asynchronously:
    /// the handler runs when Ruta's main run loop gets to it, a moment later
    /// if the main thread is busy (drawing the preview, say). By then the
    /// pointer may have moved on, so `NSEvent.mouseLocation`, the pointer as
    /// the handler runs, could put a release outside the zone it happened
    /// in. The event's Quartz form (`cgEvent`) carries where it happened,
    /// and its `location` is already in global display coordinates (see
    /// `CGEventGetLocation` in CGEvent.h), so it needs no conversion.
    ///
    /// AppKit has a Quartz form for every event the window server sends, so
    /// the fallback, the pointer where it is now, is only there so that an
    /// event is never lost: a lost release would leave the preview on screen
    /// until the next press.
    private static func location(of event: NSEvent) -> CGPoint? {
        if let location = event.cgEvent?.location {
            return location
        }
        guard let primary = NSScreen.screens.first else { return nil }
        return CoordinateConversion.globalPoint(
            fromAppKit: NSEvent.mouseLocation, primaryDisplayHeight: primary.frame.height)
    }
}

extension MouseEvent {
    /// The mouse event an AppKit event of `type` stands for, at `point`;
    /// nil for any type but the left button's three.
    ///
    /// - Parameter point: Where it happened, in global display coordinates.
    init?(_ type: NSEvent.EventType, at point: CGPoint) {
        switch type {
        case .leftMouseDown: self = .pressed(point)
        case .leftMouseDragged: self = .dragged(point)
        case .leftMouseUp: self = .released(point)
        default: return nil
        }
    }
}
