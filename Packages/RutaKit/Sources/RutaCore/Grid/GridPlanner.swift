import CoreGraphics

// CONTRACT STUB. Wave 1's `core-grid` slice implements the bodies.
// The public signatures are the contract other slices build against.

/// Lays windows out in a smart grid. Pure: no side effects.
public struct GridPlanner: Sendable {
    public var options: GridOptions
    /// Space between neighboring cells, in points.
    public var innerGap: CGFloat

    public init(options: GridOptions, innerGap: CGFloat) {
        self.options = options
        self.innerGap = innerGap
    }

    /// Candidate shapes for `count` windows in an area of `size`, best first.
    ///
    /// Never empty when `count >= 1`. If no shape fits the row and column
    /// limits, the limits are relaxed rather than returning nothing: the
    /// result is then the single shape with `maxColumns` columns and as many
    /// rows as needed. See ``GridShapeRanker`` for how shapes are scored.
    public func rankedShapes(count: Int, in size: CGSize) -> [GridShape] {
        GridShapeRanker(options: options, gap: innerGap).rankedShapes(count: count, in: size)
    }

    /// Frames for `count` slots laid out as `shape` inside `area`, in slot
    /// order (left to right, then top to bottom). Slot 0 is the primary slot:
    /// the larger one under ``UnevenStrategy/focusedLarger``.
    public func slotFrames(shape: GridShape, count: Int, in area: CGRect) -> [CGRect] {
        fatalError("Not implemented: wave1/core-grid")
    }

    /// The complete plan: orders `windows`, picks the `variant`-th ranked shape
    /// (wrapping around), and assigns each window a slot.
    ///
    /// - Parameters:
    ///   - area: The usable area, with screen-edge gaps already removed.
    ///   - appOrder: Bundle identifiers in the order their windows should
    ///     appear, for saved groups. Apps not listed follow, in order of first
    ///     appearance.
    public func plan(windows: [WindowSnapshot], in area: CGRect, variant: Int, appOrder: [String]) -> TilePlan {
        fatalError("Not implemented: wave1/core-grid")
    }
}
