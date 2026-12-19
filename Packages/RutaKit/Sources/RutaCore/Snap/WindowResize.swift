import CoreGraphics

/// Which way the "larger" and "smaller" actions change a window.
enum ResizeDirection: Hashable, Sendable {
    case larger
    case smaller
}

/// The "larger" and "smaller" actions: grow or shrink a window by one step.
///
/// Every edge of the window moves `step` points, outward for larger and inward
/// for smaller, so a free-floating window keeps its center and changes by
/// twice the step in each dimension. An edge that
/// touches the edge of the usable area is *pinned* and stays put instead: a
/// window snapped to the left half grows to the right, and one snapped to the
/// top-left quarter grows right and down. Without pins, "larger" would push a
/// snapped window off the screen edge, only for the area to clip it back.
///
/// The result always lies inside the area. A window that starts partly outside
/// is pulled in first (see ``SnapGeometry/fit(_:in:)``), and growing stops at
/// the area's edges.
struct WindowResize: Hashable, Sendable {
    let direction: ResizeDirection
    /// How far each moving edge travels, in points. Positive and finite:
    /// ``SnapPlanner`` passes ``SnapOptions/resizeStep`` after
    /// ``SnapOptions/validated()`` has forced it into range, so "larger" can
    /// never shrink a window or "smaller" push one out of the area.
    let step: CGFloat

    /// The smallest size "smaller" shrinks a window to in `area`: a quarter of
    /// the area in each dimension, but at least 200 × 150 points.
    ///
    /// A quarter of the area keeps a shrunken window big enough to work in,
    /// while still letting "smaller" shrink a third-width tile. The 200 × 150
    /// floor is for small areas, where a quarter would be too cramped to use.
    /// Width and height each stop at their own minimum, so once a window is
    /// as narrow as it may get, "smaller" can still make it shorter.
    static func minimumSize(in area: CGRect) -> CGSize {
        CGSize(width: max(200, area.width / 4), height: max(150, area.height / 4))
    }

    /// The window's new frame inside `area`, not yet rounded to whole points.
    func frame(resizing window: CGRect, in area: CGRect) -> CGRect {
        let window = SnapGeometry.fit(window, in: area)
        var horizontalPins = EdgePins(window.horizontalSegment, touching: area.horizontalSegment)
        var verticalPins = EdgePins(window.verticalSegment, touching: area.verticalSegment)
        // A maximized window touches the area on all four sides. With every
        // edge pinned, "smaller" would have nothing to move and do nothing,
        // so a maximized window shrinks about its center instead.
        if direction == .smaller, horizontalPins == .both, verticalPins == .both {
            horizontalPins = .none
            verticalPins = .none
        }
        let minimum = Self.minimumSize(in: area)
        return CGRect(
            horizontal: resize(
                window.horizontalSegment, pins: horizontalPins, within: area.horizontalSegment,
                minimumLength: minimum.width),
            vertical: resize(
                window.verticalSegment, pins: verticalPins, within: area.verticalSegment,
                minimumLength: minimum.height)
        )
    }

    private func resize(
        _ segment: AxisSegment, pins: EdgePins, within bounds: AxisSegment, minimumLength: CGFloat
    ) -> AxisSegment {
        switch direction {
        case .larger: segment.grown(by: step, pins: pins, within: bounds)
        case .smaller: segment.shrunk(by: step, pins: pins, minimumLength: minimumLength)
        }
    }
}

/// Which ends of a window's extent along one axis stay put when it's resized.
struct EdgePins: Hashable, Sendable {
    /// The lower end (left or top) stays put.
    var lower: Bool
    /// The upper end (right or bottom) stays put.
    var upper: Bool

    static let none = EdgePins(lower: false, upper: false)
    static let both = EdgePins(lower: true, upper: true)

    /// How close, in points, an end must be to the area's end to count as touching it.
    ///
    /// Ruta's own snapped frames touch the (whole-point) area exactly, but a
    /// window can end up a point off an edge: an app may nudge the frame it
    /// was given, or the window was placed by hand or by another tool. A
    /// point of slack still treats such a window as snapped to that edge.
    static let touchTolerance: CGFloat = 1

    /// How many ends are free to move: 0, 1 or 2.
    var freeEndCount: Int {
        (lower ? 0 : 1) + (upper ? 0 : 1)
    }
}

extension EdgePins {
    /// Pins each end of `segment` that touches the same end of `bounds`.
    ///
    /// Declared in an extension so the struct keeps its memberwise initializer.
    init(_ segment: AxisSegment, touching bounds: AxisSegment) {
        self.init(
            lower: segment.lower <= bounds.lower + Self.touchTolerance,
            upper: segment.upper >= bounds.upper - Self.touchTolerance
        )
    }
}

extension AxisSegment {
    /// This segment with each free end moved `step` points outward, stopping
    /// at the ends of `bounds`.
    func grown(by step: CGFloat, pins: EdgePins, within bounds: AxisSegment) -> AxisSegment {
        AxisSegment(
            lower: pins.lower ? lower : max(lower - step, bounds.lower),
            upper: pins.upper ? upper : min(upper + step, bounds.upper)
        )
    }

    /// This segment with each free end moved up to `step` points inward, never
    /// shorter than `minimumLength`.
    ///
    /// When a full step would go below the minimum, the free ends share the
    /// room that's left equally, so a floating window still keeps its center.
    /// A segment already shorter than the minimum stays as it is: shrinking
    /// never makes a window bigger.
    func shrunk(by step: CGFloat, pins: EdgePins, minimumLength: CGFloat) -> AxisSegment {
        let freeEnds = pins.freeEndCount
        guard freeEnds > 0 else { return self }
        let room = max(0, length - minimumLength)
        let inset = min(step, room / CGFloat(freeEnds))
        return AxisSegment(
            lower: pins.lower ? lower : lower + inset,
            upper: pins.upper ? upper : upper - inset
        )
    }
}
