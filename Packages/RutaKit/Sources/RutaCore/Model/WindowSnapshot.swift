import CoreGraphics

/// An immutable reading of one window, taken when a command runs.
///
/// Ruta never caches these between commands: Accessibility is the source of
/// truth, so every command takes fresh snapshots.
public struct WindowSnapshot: Hashable, Sendable, Identifiable {
    /// The window's stable identity.
    public let id: WindowID
    /// The app that owns the window.
    public let app: RunningApplication
    /// The window title, which may be empty.
    public let title: String
    /// The window's frame in global display coordinates (see ``CoordinateConversion``).
    public let frame: CGRect
    /// True for the focused window of the frontmost app.
    public let isFocused: Bool

    /// Creates a snapshot of one window.
    public init(id: WindowID, app: RunningApplication, title: String, frame: CGRect, isFocused: Bool) {
        self.id = id
        self.app = app
        self.title = title
        self.frame = frame
        self.isFocused = isFocused
    }
}
