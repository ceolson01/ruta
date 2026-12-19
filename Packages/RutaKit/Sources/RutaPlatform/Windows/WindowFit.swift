import CoreGraphics

/// Where a window goes when its app won't take the full target size.
///
/// Apps can refuse part of a size: terminals resize in whole character
/// cells, and many windows have a minimum or fixed size. Left at the
/// target's top-left corner, such a window leaves an uneven gap on the right
/// and bottom of its cell. Centering it splits the gap evenly, which looks
/// deliberate in a grid.
enum WindowFit {
    /// How much smaller than the target a window may be before Ruta
    /// re-centers it. Window sizes are whole points, while targets can be
    /// fractional (a 1512-point display split in thirds), so differences
    /// under a point are rounding, not a refusal, and aren't worth another
    /// call to the app.
    static let tolerance: CGFloat = 1

    /// Whether a window of `size` falls short of `target` on either axis.
    static func fallsShort(_ size: CGSize, of target: CGRect) -> Bool {
        size.width < target.width - tolerance || size.height < target.height - tolerance
    }

    /// The origin for a window of `size` inside `target`.
    ///
    /// On each axis where the window is smaller than the target, it is
    /// centered. On an axis where it fills or overflows the target, it stays
    /// at the target's edge, so an oversized window never moves further off
    /// its display than the plan put it.
    static func origin(for size: CGSize, centeredIn target: CGRect) -> CGPoint {
        CGPoint(
            x: target.minX + max(0, target.width - size.width) / 2,
            y: target.minY + max(0, target.height - size.height) / 2
        )
    }
}
