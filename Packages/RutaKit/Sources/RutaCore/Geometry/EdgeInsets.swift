import CoreGraphics

/// Distances in from each edge of a rectangle, in points.
///
/// Uses global display coordinates, so `top` is the edge with the smallest y.
public struct EdgeInsets: Hashable, Sendable, Codable {
    public var top: CGFloat
    public var left: CGFloat
    public var bottom: CGFloat
    public var right: CGFloat

    public init(top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    public init(all value: CGFloat) {
        self.init(top: value, left: value, bottom: value, right: value)
    }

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
