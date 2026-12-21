import CoreGraphics
import RutaCore

/// A snap aimed at one window on one display, rather than at the focused
/// window on the display it's on, as ``RutaCommand/snap(_:)`` is.
///
/// Drag-to-snap makes one when the user drops a window on a snap zone
/// (``DragToSnap``). The window being dragged isn't always the focused one
/// (a window dragged by its title bar while its app stays in the background,
/// say), and it belongs on the display under the pointer, even while most of
/// it still hangs over the display it came from.
///
/// ``CommandDispatcher/submit(_:)-(WindowSnapRequest)`` carries it out the
/// way it carries out a snap command, in the same queue, so Undo Last
/// Layout, Restore and cycling treat a drop like a key press.
public struct WindowSnapRequest: Hashable, Sendable {
    /// The window to snap.
    public let window: WindowID
    /// Its app's process: the dispatcher reads only that app's windows.
    public let owner: ProcessID
    /// Where to put the window.
    public let action: SnapAction
    /// The display to put it on.
    public let display: DisplayID
    /// Where the window was before the user moved it toward this snap, when
    /// that differs from where it is now: the frame it had before a drag.
    ///
    /// Undo Last Layout and Restore put the window back here, not at the
    /// spot it was dropped on (pushed against the screen edge, half off the
    /// display), which nobody would want it back at. And a window that Ruta
    /// had placed before the drag keeps its Restore frame from before then.
    public let frameBeforeDrag: CGRect?
    /// The press of the mouse button that dropped the window, as
    /// drag-to-snap numbers them (``RestoreSizeRequest/press``); nil for a
    /// snap that didn't come from a drag.
    ///
    /// Drag-to-snap asks for the snap the moment the button comes up on a
    /// zone, so the drop keeps its place in the queue, but it can't always
    /// tell by then that the press was a drag at all. When the press's
    /// request to give the window its own size back found the window
    /// resized since the press (``RestoreSizeOutcome/beingResized``),
    /// usually by an edge during the press itself, the dispatcher skips
    /// this drop: see "A drop that was a resize" in ``CommandDispatcher``
    /// for which resizes count.
    public let press: Int?

    /// A request to snap `window` of `owner` with `action` on `display`,
    /// dropped there by press `press`.
    public init(
        window: WindowID, owner: ProcessID, action: SnapAction, display: DisplayID, frameBeforeDrag: CGRect? = nil,
        press: Int? = nil
    ) {
        self.window = window
        self.owner = owner
        self.action = action
        self.display = display
        self.frameBeforeDrag = frameBeforeDrag
        self.press = press
    }
}

extension WindowSnapshot {
    /// The same window with `frame` in place of its own: how it was before
    /// it moved there, for the history the dispatcher keeps.
    func withFrame(_ frame: CGRect) -> WindowSnapshot {
        WindowSnapshot(id: id, app: app, title: title, frame: frame, isFocused: isFocused)
    }
}
