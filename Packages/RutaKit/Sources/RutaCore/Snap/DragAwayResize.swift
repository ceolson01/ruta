import CoreGraphics

/// Where a window goes when Ruta gives it its own size back as the user
/// drags it away from where Ruta placed it.
///
/// The user is holding the window by its title bar, so the point they
/// grabbed has to stay under the pointer. Resized around any other point,
/// the window would jump away from the pointer, or slide out from under it.
/// So, as with macOS's own tiling:
/// - **Across**, the grabbed point keeps its place in proportion: grabbed a
///   quarter of the way along the title bar, it's a quarter of the way
///   along the new width. A window that gets narrower shrinks toward the
///   pointer from both sides.
/// - **Down**, it keeps its distance from the top edge, where the title bar
///   is, so the top edge stays put. Only when the new height is shorter
///   than that distance does the top come down, just far enough that the
///   grabbed point is still on the window, on its bottom edge.
///
/// Pure geometry in global display coordinates (origin at the top-left of
/// the primary display, y down), so it's tested without a screen.
public enum DragAwayResize {
    /// The frame for a window now at `window`, resized to `size` around the
    /// point the user grabbed it at.
    ///
    /// - Parameters:
    ///   - window: The window's frame now, partway through the drag.
    ///   - size: The size to give it.
    ///   - grabOffset: Where the user grabbed the window, measured from its
    ///     top-left corner. A drag by the title bar keeps this the same the
    ///     whole way, because the window moves with the pointer. A point
    ///     outside the window (which a press on the window can't produce)
    ///     is treated as the nearest point on its edge.
    /// - Returns: A frame of `size`, with its origin rounded to whole
    ///   points, where windows sit. Given the size it already has, a window
    ///   at whole points stays exactly where it is.
    public static func frame(resizing window: CGRect, to size: CGSize, grabbedAt grabOffset: CGPoint) -> CGRect {
        let grab = CGPoint(x: window.minX + grabOffset.x, y: window.minY + grabOffset.y)
        // How far along the width the grab is: 0 at the left edge, 1 at the
        // right. A window with no width has no "along"; its left edge goes.
        let fractionAcross = window.width > 0 ? min(max(grabOffset.x / window.width, 0), 1) : 0
        let distanceFromTop = min(max(grabOffset.y, 0), size.height)
        let origin = CGPoint(x: grab.x - fractionAcross * size.width, y: grab.y - distanceFromTop)
        return CGRect(origin: CGPoint(x: origin.x.rounded(), y: origin.y.rounded()), size: size)
    }
}
