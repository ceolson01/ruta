import CoreGraphics

/// Where to put a small window so it stands next to a bigger one and covers
/// as little of it as possible.
///
/// Onboarding uses it to stay beside System Settings while the user follows
/// its steps there. Pure geometry in global display coordinates (origin at
/// the top-left of the primary display, y down), so it's tested without a
/// screen.
public enum BesidePlacement {
    /// The origin for a window of `size` next to `anchor`, inside `area`.
    ///
    /// Horizontally, in order of preference:
    /// 1. To the right of `anchor`, `gap` away, when that fits in `area`.
    /// 2. To the left, when that fits.
    /// 3. Against the edge of `area` on the side with more room (the right
    ///    on a tie), so it overlaps `anchor` as little as it can.
    ///
    /// Vertically, the top lines up with the anchor's top, moved only as far
    /// as needed to stay inside `area`. A window bigger than `area` keeps its
    /// top-left corner inside it. The result is rounded to whole points.
    ///
    /// - Parameters:
    ///   - size: The size of the window to place.
    ///   - anchor: The frame of the window to stand beside.
    ///   - area: Where the window may go, usually the visible frame of the
    ///     anchor's display.
    ///   - gap: The space kept from `anchor` and from the edges of `area`.
    public static func origin(for size: CGSize, beside anchor: CGRect, within area: CGRect, gap: CGFloat) -> CGPoint {
        let lowestX = area.minX + gap
        let highestX = area.maxX - gap - size.width
        let rightOfAnchor = anchor.maxX + gap
        let leftOfAnchor = anchor.minX - gap - size.width

        let x: CGFloat
        if rightOfAnchor >= lowestX, rightOfAnchor <= highestX {
            x = rightOfAnchor
        } else if leftOfAnchor >= lowestX, leftOfAnchor <= highestX {
            x = leftOfAnchor
        } else {
            let roomOnRight = area.maxX - anchor.maxX
            let roomOnLeft = anchor.minX - area.minX
            x = roomOnLeft > roomOnRight ? lowestX : highestX
        }

        let highestY = area.maxY - gap - size.height
        let y = min(anchor.minY, highestY)

        // `max` last, so a window too big for `area` keeps its top-left
        // corner inside it rather than being pushed off the top or left.
        return CGPoint(x: max(x, lowestX).rounded(), y: max(y, area.minY + gap).rounded())
    }
    /// The origin that takes a window at `frame` out of the middle of `area`,
    /// to its right edge, for when the other window isn't there to measure
    /// yet. New windows tend to open near the middle.
    ///
    /// The window keeps its height on screen, moved only as far as needed to
    /// stay inside `area`. The result is rounded to whole points.
    ///
    /// - Parameters:
    ///   - frame: Where the window is now.
    ///   - area: Where the window may go, usually its display's visible frame.
    ///   - gap: The space kept from the edges of `area`.
    public static func originAside(for frame: CGRect, within area: CGRect, gap: CGFloat) -> CGPoint {
        let x = area.maxX - gap - frame.width
        let y = min(frame.minY, area.maxY - gap - frame.height)
        return CGPoint(x: max(x, area.minX + gap).rounded(), y: max(y, area.minY + gap).rounded())
    }
}
