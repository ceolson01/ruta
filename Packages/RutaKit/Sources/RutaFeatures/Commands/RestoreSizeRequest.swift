import CoreGraphics
import RutaCore

/// A window Ruta snapped or tiled, which the user has started dragging
/// away: give it back its own size.
///
/// "Its own size" is the size of its Restore frame (``RestoreFrames``): the
/// size it had before Ruta's latest streak of moves. That's what macOS's
/// own tiling does, and what someone dragging a snapped or tiled window off
/// its spot expects: the window they had, not a half-screen slab. Only a
/// window still at a size Ruta chose gets it back; one the user has made
/// larger or smaller since keeps theirs.
///
/// Drag-to-snap makes one (``DragToSnap``) once the pointer is a few points
/// from where the button went down (``DragSnapTracker/dragAwayDistance``),
/// when the dispatcher said, as the drag began, that the window has a size
/// to get back (``CommandDispatcher/shouldRestoreSize(for:at:)``).
/// ``CommandDispatcher/restoreSize(_:isLatestPress:answer:)`` queues it at
/// once and carries it out in the same queue as every other move, so it
/// never races a hotkey, and answers how it went (``RestoreSizeOutcome``):
/// drag-to-snap needs that to tell Ruta's resize from the user's.
public struct RestoreSizeRequest: Hashable, Sendable {
    /// The press of the mouse button that started the drag, as drag-to-snap
    /// numbers them. The answer goes to that drag and no later one, and the
    /// request doesn't resize the window if the user has pressed again by
    /// the time it runs: it belongs to a drag that's over.
    ///
    /// The dispatcher also goes by it to skip the drop that ends the drag,
    /// if one does, when the request finds the window resized since the
    /// press (``RestoreSizeOutcome/beingResized``). It reads the window for
    /// that whether or not the user has pressed again, and a resize during
    /// a later press counts too: see "A drop that was a resize" in
    /// ``CommandDispatcher``.
    public let press: Int
    /// The window being dragged.
    public let window: WindowID
    /// Its app's process: the dispatcher reads only that app's windows.
    public let owner: ProcessID
    /// The window's frame when the button went down, before the drag moved
    /// it. The streak is checked against this frame, not the window's frame
    /// when the request runs: by then the drag has moved the window, so it's
    /// never where Ruta left it.
    public let frameAtPress: CGRect
    /// Where the button went down, in global display coordinates.
    public let pressPoint: CGPoint

    /// A request to give `window` of `owner`, pressed at `pressPoint` while
    /// at `frameAtPress` (press number `press`), its own size back.
    public init(press: Int, window: WindowID, owner: ProcessID, frameAtPress: CGRect, pressPoint: CGPoint) {
        self.press = press
        self.window = window
        self.owner = owner
        self.frameAtPress = frameAtPress
        self.pressPoint = pressPoint
    }

    /// Where the user grabbed the window, measured from its top-left corner.
    ///
    /// A drag by the title bar moves the window with the pointer, so this
    /// stays the same the whole drag: applied to wherever the window is when
    /// the request runs, it finds the point under the pointer then.
    public var grabOffset: CGPoint {
        CGPoint(x: pressPoint.x - frameAtPress.minX, y: pressPoint.y - frameAtPress.minY)
    }
}

/// How a ``RestoreSizeRequest`` went: the answer drag-to-snap gets from
/// ``CommandDispatcher/restoreSize(_:isLatestPress:answer:)``.
///
/// More than whether the window was resized, because one reason for
/// leaving it alone changes what becomes of the press. Drag-to-snap takes a
/// press for a drag when the window moves, and resizing a window by its
/// left or top edge moves it too. An app that reports the move before the
/// resize passes for a drag until the dispatcher reads the window and finds
/// it another size than at the press. That decline gets a case of its own,
/// so drag-to-snap and the dispatcher can act on exactly it, and on none of
/// the others.
public enum RestoreSizeOutcome: Hashable, Sendable {
    /// Ruta gave the window its own size back. The window's resizes for
    /// the rest of the drag are Ruta's.
    case resized
    /// Left at its size because it's another size than at the press
    /// (``FrameMatch/reportsSameSize(_:_:)``), as read when the request
    /// ran. A drag by the title bar never changes the size, so the window
    /// was resized since the press. Most often the press itself is resizing
    /// it by an edge, but a resize during a later press, by the app, or a
    /// zoom counts the same. Drag-to-snap ends the drag, if it's still
    /// under way; if the button came up on a zone first, the dispatcher
    /// skips the drop that asked to snap it, so the window stays at the
    /// user's latest size (see "A drop that was a resize" in
    /// ``CommandDispatcher``).
    case beingResized
    /// Left at its size for any other reason: the window is no longer where
    /// Ruta left it (a hotkey moved it first, say), it can't be read, it's
    /// an ignored app's, it has its own size already, the user has pressed
    /// again, or the move failed. None of these says the press wasn't a
    /// drag, so the drag goes on, and its resizes from here are the user's.
    case declined
}
