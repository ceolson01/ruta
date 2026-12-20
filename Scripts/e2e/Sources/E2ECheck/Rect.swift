import Foundation

/// A rectangle in the dump's global display coordinates: origin at the
/// top-left of the primary display, y growing downward, in points.
public struct Rect: Decodable, Equatable, Sendable, CustomStringConvertible {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }

    public var description: String {
        "(\(x.pretty), \(y.pretty), \(width.pretty)×\(height.pretty))"
    }

    public func contains(x pointX: Double, y pointY: Double) -> Bool {
        pointX >= minX && pointX < maxX && pointY >= minY && pointY < maxY
    }

    /// Whether every edge is within `tolerance` points of `other`'s.
    ///
    /// Ruta rounds every edge to a whole point, and a window can settle a
    /// point off, so exact equality would fail for no reason.
    public func isClose(to other: Rect, tolerance: Double = Rect.tolerance) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(maxX - other.maxX) <= tolerance && abs(maxY - other.maxY) <= tolerance
    }

    /// Whether the two share any area. Rectangles that only touch don't.
    ///
    /// Anything less than `tolerance` of overlap counts as touching, for the
    /// same rounding reason as ``isClose(to:tolerance:)``.
    public func overlaps(_ other: Rect, tolerance: Double = Rect.tolerance) -> Bool {
        min(maxX, other.maxX) - max(minX, other.minX) > tolerance
            && min(maxY, other.maxY) - max(minY, other.minY) > tolerance
    }

    /// Whether `other` lies inside this rectangle, give or take `tolerance`.
    public func contains(_ other: Rect, tolerance: Double = Rect.tolerance) -> Bool {
        other.minX >= minX - tolerance && other.minY >= minY - tolerance
            && other.maxX <= maxX + tolerance && other.maxY <= maxY + tolerance
    }

    /// This rectangle with `gaps` taken off its edges.
    public func inset(by gaps: Gaps) -> Rect {
        Rect(
            x: x + gaps.left, y: y + gaps.top,
            width: max(0, width - gaps.left - gaps.right),
            height: max(0, height - gaps.top - gaps.bottom))
    }

    /// How far apart two frames may be and still be "the same", in points.
    public static let tolerance = 2.0
}

extension Double {
    /// A short rendering for messages: whole numbers without a decimal point.
    fileprivate var pretty: String {
        rounded() == self ? String(Int(self)) : String(format: "%.1f", self)
    }
}
