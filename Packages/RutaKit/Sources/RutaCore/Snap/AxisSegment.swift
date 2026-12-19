import CoreGraphics

/// One of the two axes of the screen.
enum LayoutAxis: Hashable, Sendable {
    /// The x axis, left to right.
    case horizontal
    /// The y axis, top to bottom (global display coordinates grow downward).
    case vertical

    /// The axis at a right angle to this one.
    var other: LayoutAxis {
        switch self {
        case .horizontal: .vertical
        case .vertical: .horizontal
        }
    }
}

/// A stretch of one axis: a rectangle's horizontal extent (`minX...maxX`) or
/// its vertical extent (`minY...maxY`).
///
/// Snapping treats the x and y axes the same way. Splitting an area into
/// halves, keeping a window inside an area, carrying a window to another
/// display: each is one calculation done once per axis. Writing it once, for a
/// segment, keeps the x and y code from drifting apart, and makes each piece
/// small enough to test on its own.
struct AxisSegment: Hashable, Sendable {
    /// The end with the smaller coordinate: the left edge, or the top edge.
    var lower: CGFloat
    /// The end with the larger coordinate: the right edge, or the bottom edge.
    var upper: CGFloat

    var length: CGFloat { upper - lower }
    var mid: CGFloat { (lower + upper) / 2 }
}

extension AxisSegment {
    /// The segment that starts at `lower` and is `length` long.
    ///
    /// Declared in an extension so the struct keeps its memberwise
    /// `init(lower:upper:)`.
    init(lower: CGFloat, length: CGFloat) {
        self.init(lower: lower, upper: lower + length)
    }
}

// MARK: - Placing a segment within bounds

extension AxisSegment {
    /// This segment moved, and shortened if it's longer than `bounds`, so that
    /// it lies within `bounds`.
    ///
    /// It moves as little as possible: a segment already inside `bounds` stays
    /// where it is, and one that sticks out moves just far enough to come back in.
    func fitted(in bounds: AxisSegment) -> AxisSegment {
        let length = min(self.length, bounds.length)
        let lower = min(max(self.lower, bounds.lower), bounds.upper - length)
        return AxisSegment(lower: lower, length: length)
    }

    /// A segment as long as this one (shortened to fit, if needed), centered in `bounds`.
    func centered(in bounds: AxisSegment) -> AxisSegment {
        let length = min(self.length, bounds.length)
        return AxisSegment(lower: bounds.mid - length / 2, length: length)
    }

    /// This segment's position and length relative to `source`, applied to `destination`.
    ///
    /// A segment that starts a quarter of the way along `source` and is half as
    /// long as it becomes one that starts a quarter of the way along
    /// `destination` and is half as long as *that*. This is how a window keeps
    /// its place when it moves to a display of a different size.
    ///
    /// - Precondition: `source` has a positive length.
    func mapped(from source: AxisSegment, to destination: AxisSegment) -> AxisSegment {
        let scale = destination.length / source.length
        return AxisSegment(
            lower: destination.lower + (lower - source.lower) * scale,
            length: length * scale
        )
    }
}

// MARK: - Rounding

extension AxisSegment {
    /// This segment with each end rounded to the nearest whole point, halves going up.
    ///
    /// Each *end* is rounded, rather than the start and the length, so that two
    /// segments that meet (or sit a whole-point gap apart) before rounding
    /// still do afterwards: they share the coordinate where they meet, and the
    /// same coordinate always rounds the same way.
    ///
    /// Rounding to the nearest whole point never crosses one, so a segment
    /// that lies within whole-point bounds still does once rounded. That is
    /// why ``SnapPlanner`` first shrinks its area with ``roundedInward()``.
    func roundedToWholePoints() -> AxisSegment {
        AxisSegment(lower: Self.roundHalfUp(lower), upper: Self.roundHalfUp(upper))
    }

    /// The whole-point segment inside this one: the lower end rounded up and
    /// the upper end rounded down.
    ///
    /// Rounding the ends of an *area* outward, or to the nearest point, could
    /// put a window up to half a point outside it. A segment with no whole
    /// point inside it becomes empty, at its rounded-up lower end.
    func roundedInward() -> AxisSegment {
        let lower = self.lower.rounded(.up)
        return AxisSegment(lower: lower, upper: max(lower, upper.rounded(.down)))
    }

    /// Rounds to the nearest whole number, with halves going up (toward +∞).
    ///
    /// The standard `rounded()` sends halves *away from zero*: 0.5 becomes 1
    /// but -0.5 becomes -1. Displays left of or above the primary display have
    /// negative coordinates, so with that rule an 8-point gap from -4.5 to 3.5
    /// would round to -5...4 and grow to 9 points. Rounding halves up gives
    /// -4...4 instead. It shifts with the value (`x + 1` rounds to the rounding
    /// of `x`, plus 1), so whole-point distances survive anywhere on the desktop.
    static func roundHalfUp(_ value: CGFloat) -> CGFloat {
        (value + 0.5).rounded(.down)
    }
}

// MARK: - Rectangles as two segments

extension CGRect {
    /// The rectangle that spans `horizontal` across and `vertical` down.
    init(horizontal: AxisSegment, vertical: AxisSegment) {
        self.init(x: horizontal.lower, y: vertical.lower, width: horizontal.length, height: vertical.length)
    }

    /// The rectangle's extent along the x axis, `minX...maxX`.
    var horizontalSegment: AxisSegment { AxisSegment(lower: minX, upper: maxX) }

    /// The rectangle's extent along the y axis, `minY...maxY`.
    var verticalSegment: AxisSegment { AxisSegment(lower: minY, upper: maxY) }

    /// The rectangle's extent along `axis`.
    func segment(along axis: LayoutAxis) -> AxisSegment {
        switch axis {
        case .horizontal: horizontalSegment
        case .vertical: verticalSegment
        }
    }
}
