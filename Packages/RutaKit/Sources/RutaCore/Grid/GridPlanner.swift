import CoreGraphics

/// Lays windows out in a smart grid. Pure: no side effects.
///
/// Planning takes three steps, each in its own type:
///
/// 1. **Choose a shape.** ``GridShapeRanker`` scores every rows × columns
///    shape that fits the window count and ranks them. Six windows on a wide
///    display become 2×3, never 1×6. The display's orientation, not the
///    area's shape, decides the limits, so a Dock on one side can't change
///    them.
/// 2. **Order the windows.** ``WindowOrdering`` decides which window fills
///    which slot: the focused window first, then grouped by app, by default.
/// 3. **Place the slots.** The ``UnevenStrategy`` decides which cells each
///    slot covers when the windows don't fill the grid, and ``AxisDivision``
///    turns cells into frames on whole points with exact gaps, by the same
///    rules snapping uses.
public struct GridPlanner: Sendable {
    /// How many of the best-ranked shapes pressing a tile hotkey again cycles
    /// through. Each press should offer a real alternative, and the way back
    /// to the best shape should stay short. With the default limits there are
    /// never more than three candidates anyway; with higher limits, the shapes
    /// past the third are slivers, such as one row of many narrow columns.
    static let cycleVariantLimit = 3

    /// How shapes are chosen and filled. Always validated: see
    /// ``init(options:innerGap:)``.
    public let options: GridOptions
    /// Space between neighboring cells, in points. Always validated: see
    /// ``init(options:innerGap:)``. Layouts round it to whole points, and
    /// drop it if the gaps alone would fill the area.
    public let innerGap: CGFloat

    /// A planner for these settings.
    ///
    /// Both are validated here, by ``GridOptions/validated()`` and the same
    /// rule ``GapOptions/validated()`` applies to an inner gap, so the planner
    /// works with any values, including ones from a hand-edited config that
    /// never went through ``RutaConfig/validated()``. The rules live in those
    /// methods only.
    ///
    /// - Parameters:
    ///   - options: How shapes are ranked and how windows fill them.
    ///   - innerGap: ``GapOptions/inner``. The screen-edge gaps aren't needed:
    ///     the area passed to ``plan(windows:in:orientation:variant:appOrder:)``
    ///     already leaves them out.
    public init(options: GridOptions, innerGap: CGFloat) {
        self.options = options.validated()
        self.innerGap = GapOptions.validatedInnerGap(innerGap)
    }

    /// Candidate shapes for `count` windows in an area of `size` on a display
    /// with `orientation`, best first.
    ///
    /// Never empty when `count >= 1`. The row and column limits follow
    /// `orientation`: as named on a landscape or square display, swapped on
    /// a portrait one. If no shape fits them, the row limit is relaxed rather
    /// than returning nothing: the result is then the single shape with as
    /// many columns as the column limit allows and as many rows as needed.
    /// See ``GridShapeRanker`` for how shapes are scored.
    ///
    /// - Parameters:
    ///   - size: The usable area's size. Cells are scored by their aspect in it.
    ///   - orientation: The orientation of the display the area is on, from
    ///     its full frame (``DisplayOrientation/init(of:)``). It sets the
    ///     limits and breaks ties. It isn't taken from `size`: the Dock can
    ///     leave a square display's usable area taller than wide.
    public func rankedShapes(count: Int, in size: CGSize, orientation: DisplayOrientation) -> [GridShape] {
        GridShapeRanker(options: options, gap: innerGap).rankedShapes(count: count, in: size, orientation: orientation)
    }

    /// Frames for `count` slots laid out as `shape` inside `area`, in slot order.
    ///
    /// Slot order is reading order (left to right, then top to bottom), with
    /// one exception. Under ``UnevenStrategy/focusedLarger``, slot 0 is the
    /// focused window's and, when the windows leave cells empty, it takes
    /// them over to become the largest slot: it grows down the first column
    /// if they fit there, and along the first row otherwise. The other slots
    /// follow in reading order over the cells it leaves.
    ///
    /// Every edge is a whole point, neighbors are exactly ``innerGap`` apart,
    /// and no frame leaves `area` (a fractional area is first shrunk to whole
    /// points). Frames never overlap.
    ///
    /// - Precondition: `count` is between 0 and `shape.capacity`.
    public func slotFrames(shape: GridShape, count: Int, in area: CGRect) -> [CGRect] {
        let rowDivision = AxisDivision(area.verticalSegment, cellCount: shape.rows, gap: innerGap)
        return options.unevenStrategy.slots(for: count, in: shape).map { slot in
            slot.frame(in: area, rowDivision: rowDivision, gap: innerGap)
        }
    }

    /// The complete plan: orders `windows`, picks the `variant`-th ranked shape
    /// (wrapping around), and assigns each window a slot.
    ///
    /// With no windows the plan is empty: no placements, shape 1×1, variant 0
    /// and a `variantCount` of 0, which tells a caller there is nothing to
    /// cycle through.
    ///
    /// - Parameters:
    ///   - area: The usable area, with screen-edge gaps already removed.
    ///   - orientation: The orientation of the display `area` is on, from its
    ///     full frame (``DisplayOrientation/init(of:)``), which decides the
    ///     grid's limits. See ``rankedShapes(count:in:orientation:)``.
    ///   - variant: Which ranked shape to use, starting at 0 for the best.
    ///     Any integer is allowed: it wraps around the variants, so a caller
    ///     can just add 1 on each repeat press.
    ///   - appOrder: Bundle identifiers in the order their windows should
    ///     appear, for saved groups. Apps not listed follow, in order of first
    ///     appearance.
    public func plan(
        windows: [WindowSnapshot], in area: CGRect, orientation: DisplayOrientation, variant: Int, appOrder: [String]
    ) -> TilePlan {
        guard !windows.isEmpty else {
            return TilePlan(layout: LayoutPlan(), shape: GridShape(rows: 1, columns: 1), variant: 0, variantCount: 0)
        }
        let variants = cycleVariants(count: windows.count, in: area.size, orientation: orientation)
        let index = variant.wrapped(into: variants.count)
        let shape = variants[index]

        let ordered = WindowOrdering(options: options, appOrder: appOrder).ordered(windows)
        let frames = slotFrames(shape: shape, count: ordered.count, in: area)
        let placements = zip(ordered, frames).map { window, frame in
            Placement(windowID: window.id, frame: frame)
        }
        return TilePlan(layout: LayoutPlan(placements), shape: shape, variant: index, variantCount: variants.count)
    }

    /// The shapes a repeat press cycles through, best first. Just the best one
    /// when cycling is off.
    private func cycleVariants(count: Int, in size: CGSize, orientation: DisplayOrientation) -> [GridShape] {
        let limit = options.cycleOnRepeat ? Self.cycleVariantLimit : 1
        return Array(rankedShapes(count: count, in: size, orientation: orientation).prefix(limit))
    }
}
