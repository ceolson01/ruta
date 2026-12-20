import CoreGraphics

/// What the left mouse button did, anywhere on screen, with the pointer's
/// position in global display coordinates.
///
/// Drag-to-snap follows these to see a window being dragged and dropped.
/// They carry the left button only: no other button, no scrolling, and
/// never anything from the keyboard.
public enum MouseEvent: Hashable, Sendable {
    /// The left button went down.
    case pressed(CGPoint)
    /// The pointer moved with the left button held down.
    case dragged(CGPoint)
    /// The left button came up.
    case released(CGPoint)

    /// Where the pointer was, in global display coordinates.
    public var location: CGPoint {
        switch self {
        case .pressed(let point), .dragged(let point), .released(let point): point
        }
    }
}

/// A source of ``MouseEvent``s from other apps' windows.
///
/// Watching the mouse is set up on the main thread, which is why
/// ``events()`` is main-actor isolated.
public protocol MouseEventSource: Sendable {
    /// A new, independent stream of the left button's events from now on.
    ///
    /// The source watches the mouse only while at least one stream is being
    /// consumed: it starts with the first stream and stops when the last one
    /// ends (its consuming task is cancelled). So Ruta watches the mouse
    /// exactly while a feature needs it, and turning that feature off stops
    /// the watching too.
    @MainActor func events() -> AsyncStream<MouseEvent>
}

/// An app window as the window server places it: what the pointer is over.
///
/// The window server knows a window's number, owner and frame without asking
/// its app, so finding one is quick and never waits on an app that's busy.
public struct WindowHit: Hashable, Sendable {
    /// The window's stable identity, the same one Accessibility reports.
    public let id: WindowID
    /// The app that owns the window.
    public let owner: ProcessID
    /// The window's frame in global display coordinates.
    public let frame: CGRect

    /// A window `id` of `owner`, at `frame`.
    public init(id: WindowID, owner: ProcessID, frame: CGRect) {
        self.id = id
        self.owner = owner
        self.frame = frame
    }
}

/// Finds the window under a point.
public protocol WindowHitTesting: Sendable {
    /// The ordinary app window a press of the mouse button at `point` lands
    /// on, or nil when it lands on something else: the desktop, the menu
    /// bar, the Dock, a floating panel, or one of Ruta's own windows.
    ///
    /// Asks the window server, never the app, so it's quick enough to call
    /// on every press. Main-actor isolated because AppKit answers it.
    ///
    /// - Parameter point: In global display coordinates.
    @MainActor func window(at point: CGPoint) -> WindowHit?
}
