import CoreGraphics

/// Distances in from each edge of a rectangle, in points.
///
/// Uses global display coordinates, so `top` is the edge with the smallest y.
public struct EdgeInsets: Hashable, Sendable, Codable {
    /// Inset from the top edge (smallest y).
    public var top: CGFloat
    /// Inset from the left edge.
    public var left: CGFloat
    /// Inset from the bottom edge (largest y).
    public var bottom: CGFloat
    /// Inset from the right edge.
    public var right: CGFloat

    /// Creates insets with a separate distance for each edge.
    public init(top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    /// Creates insets that are `value` on every edge.
    public init(all value: CGFloat) {
        self.init(top: value, left: value, bottom: value, right: value)
    }

    /// No inset on any edge.
    public static let zero = EdgeInsets(all: 0)
}

extension CGRect {
    /// This rectangle shrunk by `insets`. Never returns a negative size.
    public func inset(by insets: EdgeInsets) -> CGRect {
        let width = max(0, size.width - insets.left - insets.right)
        let height = max(0, size.height - insets.top - insets.bottom)
        return CGRect(x: minX + insets.left, y: minY + insets.top, width: width, height: height)
    }
}
