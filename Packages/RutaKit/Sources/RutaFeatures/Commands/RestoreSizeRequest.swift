import CoreGraphics
import RutaCore

/// A window Ruta placed, which the user has started dragging away: give it
/// back its own size.
///
/// "Its own size" is the size of its Restore frame (``RestoreFrames``): the
/// size it had before Ruta's latest streak of moves. That's what macOS's
/// own tiling does, and what someone dragging a snapped or tiled window off
/// its spot expects: the window they had, not a half-screen slab.
///
/// Drag-to-snap makes one (``DragToSnap``) as the drag begins, when the
/// dispatcher says the window has a size to get back
/// (``CommandDispatcher/shouldRestoreSize(for:at:)``).
/// ``CommandDispatcher/submit(_:)-(RestoreSizeRequest)`` carries it out in
/// the same queue as every other move, so it never races a hotkey.
public struct RestoreSizeRequest: Hashable, Sendable {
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
    /// at `frameAtPress`, its own size back.
    public init(window: WindowID, owner: ProcessID, frameAtPress: CGRect, pressPoint: CGPoint) {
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
