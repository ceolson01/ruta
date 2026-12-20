import CoreGraphics

/// Decides whether two frames or sizes of one window count as the same.
///
/// Ruta asks two different questions, and each has its own tolerance. Pick
/// the helper by the question, not by whether it compares frames or sizes.
///
/// ## Still where Ruta left it? (2 points)
/// Cycling, restore and undo ask this at the next key press, by comparing
/// the window's frame, read fresh from Accessibility, with the frame Ruta's
/// move left it at (``matches(_:_:)-(CGRect,CGRect)``). An exact comparison
/// would be too strict: some apps nudge a window by a point after a move (to
/// snap to their own grid, or rounding on a display with a fractional
/// scale), and nobody moving a window by hand lands within two points of
/// where it was.
///
/// Giving a window its own size back as it's dragged away asks the same
/// kind of question of sizes (``matches(_:_:)-(CGSize,CGSize)``): is the
/// size Ruta remembers really another size than the window has, or would
/// giving it back change nothing?
///
/// ## Resized since the press? (half a point)
/// Drag-to-snap and the dispatcher compare two reports of one window's size
/// (``reportsSameSize(_:_:)``): the window server's at the press of the
/// mouse button, and Accessibility's from a read taken later. Drag-to-snap
/// reads as the drag begins, a moment after the press. The dispatcher reads
/// when its request to give the window its own size back has its turn in
/// the queue: that can be after the button is up, and well after the press
/// if a slow command held the queue.
///
/// However far apart the two reports are, a drag by the title bar never
/// changes the window's size, and both report whole points. So anything
/// more than rounding means the window was resized in between: by an edge,
/// not dragged by its title bar. The 2 points above allow for an app's
/// nudge after one of Ruta's moves, and there's none to allow for here: a
/// drag is the user's move, not Ruta's, and the dispatcher declines before
/// it compares sizes if Ruta has moved the window since the press (the
/// streak's latest move no longer left it at its frame at the press: see
/// ``RestoreFrames``).
enum FrameMatch {
    /// How far each edge may be from where Ruta left it, in points.
    static let tolerance: CGFloat = 2
    /// How far two reports of one window's size may differ, in points, and
    /// still be the same size: rounding, and nothing more.
    static let reportTolerance: CGFloat = 0.5

    /// Whether every edge of `frame` is within ``tolerance`` of the same edge
    /// of `expected`: the window is still where Ruta left it.
    static func matches(_ frame: CGRect, _ expected: CGRect) -> Bool {
        abs(frame.minX - expected.minX) <= tolerance
            && abs(frame.minY - expected.minY) <= tolerance
            && abs(frame.maxX - expected.maxX) <= tolerance
            && abs(frame.maxY - expected.maxY) <= tolerance
    }

    /// Whether `size` is within ``tolerance`` of `expected` in both width
    /// and height: the same size as far as Ruta's own moves go, wherever
    /// the two windows are.
    ///
    /// Giving a window its own size back as it's dragged away asks this:
    /// a window whose Restore frame is the same size as where Ruta left it
    /// has no size to get back.
    static func matches(_ size: CGSize, _ expected: CGSize) -> Bool {
        abs(size.width - expected.width) <= tolerance && abs(size.height - expected.height) <= tolerance
    }

    /// Whether two reports of one window's size, `earlier` and `later`, show
    /// the same size: within ``reportTolerance`` in both width and height.
    /// `earlier` is the window server's, at the press of the mouse button;
    /// `later` is Accessibility's, from a read since, however long after.
    ///
    /// False means the window was resized in between. See "Resized since
    /// the press?" above.
    static func reportsSameSize(_ earlier: CGSize, _ later: CGSize) -> Bool {
        abs(earlier.width - later.width) <= reportTolerance && abs(earlier.height - later.height) <= reportTolerance
    }
}
