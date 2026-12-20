import CoreGraphics

/// Decides whether a window is still where Ruta left it.
///
/// Cycling, restore and undo all ask this question at the next key press, by
/// comparing the window's frame, read fresh from Accessibility, with the
/// frame Ruta's move left it at. An exact comparison would be too strict:
/// some apps nudge a window by a point after a move (to snap to their own
/// grid, or rounding on a display with a fractional scale), and nobody moving
/// a window by hand lands within two points of where it was.
enum FrameMatch {
    /// How far each edge may be from where Ruta left it, in points.
    static let tolerance: CGFloat = 2

    /// Whether every edge of `frame` is within ``tolerance`` of the same edge
    /// of `expected`.
    static func matches(_ frame: CGRect, _ expected: CGRect) -> Bool {
        abs(frame.minX - expected.minX) <= tolerance
            && abs(frame.minY - expected.minY) <= tolerance
            && abs(frame.maxX - expected.maxX) <= tolerance
            && abs(frame.maxY - expected.maxY) <= tolerance
    }

    /// Whether `size` is within ``tolerance`` of `expected` in both width
    /// and height: the same size, wherever the two windows are.
    ///
    /// Giving a window its own size back as it's dragged away asks this:
    /// a window whose Restore frame is the same size as where Ruta left it
    /// (Ruta only moved it) has no size to get back.
    static func matches(_ size: CGSize, _ expected: CGSize) -> Bool {
        abs(size.width - expected.width) <= tolerance && abs(size.height - expected.height) <= tolerance
    }
}
