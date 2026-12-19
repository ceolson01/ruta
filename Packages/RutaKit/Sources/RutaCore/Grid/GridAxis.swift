import CoreGraphics

/// One direction of a grid: a run of whole points split into equal cells,
/// with the same gap between every pair of neighbors.
///
/// A grid is two of these, one for its rows and one for its columns. Keeping
/// the arithmetic for a single axis in one type means every ``UnevenStrategy``
/// shares the same rounding rules instead of re-deriving them.
///
/// Edges are computed in floating point and then rounded to whole points, one
/// edge at a time. Rounding *edges* rather than *widths* is what keeps the
/// layout exact: two cells may differ in width by a point, but every gap is
/// exactly ``gap`` points wide and the outer edges sit exactly on the area's.
struct GridAxis: Hashable, Sendable {
    /// Where the run begins: the requested start, rounded up to a whole point.
    let start: CGFloat
    /// Where the run ends: the requested end, rounded down to a whole point.
    /// Rounding inward means a cell never pokes outside the area it was given.
    let end: CGFloat
    /// How many cells the run is split into. Always at least 1.
    let cellCount: Int
    /// The space between neighboring cells, in whole points.
    let gap: CGFloat

    /// Splits the run from `lower` to `upper` into `cellCount` equal cells.
    ///
    /// - Parameters:
    ///   - gap: The requested space between cells. It is rounded to whole
    ///     points so that every edge can be a whole point. If the gaps alone
    ///     would use up the whole run, they are dropped: windows matter more
    ///     than the space between them, so in a tiny area the cells touch
    ///     instead of shrinking to nothing.
    init(from lower: CGFloat, to upper: CGFloat, cellCount: Int, gap: CGFloat) {
        precondition(cellCount > 0, "An axis needs at least one cell")
        let start = lower.rounded(.up)
        let end = max(start, upper.rounded(.down))
        self.start = start
        self.end = end
        self.cellCount = cellCount
        self.gap = Self.wholeGap(gap, length: end - start, cellCount: cellCount)
    }

    /// The length of the run, in points.
    var length: CGFloat { end - start }

    /// The exact length of one cell before rounding. Shape scoring compares
    /// these, so that the score reflects the cells the user will actually see.
    var cellLength: CGFloat {
        (length - CGFloat(cellCount - 1) * gap) / CGFloat(cellCount)
    }

    /// The span covered by `cells`: from the leading edge of the first cell to
    /// the trailing edge of the last, including the gaps between them. A
    /// window that spans two rows gets this.
    func span(of cells: Range<Int>) -> ClosedRange<CGFloat> {
        precondition(
            !cells.isEmpty && cells.lowerBound >= 0 && cells.upperBound <= cellCount,
            "Cells \(cells) are outside an axis of \(cellCount) cells")
        // A cell's trailing edge is the next cell's leading edge minus the
        // gap. Deriving it that way, rather than rounding it separately, is
        // what guarantees every gap is exact.
        return leadingEdge(of: cells.lowerBound)...(leadingEdge(of: cells.upperBound) - gap)
    }

    /// The rounded leading edge of cell `index`.
    ///
    /// `index == cellCount` names an imaginary cell one gap past the end, so
    /// that the last real cell's trailing edge lands exactly on ``end``.
    private func leadingEdge(of index: Int) -> CGFloat {
        if index == cellCount {
            return end + gap
        }
        // Offsets from the whole-point start are never negative, so ordinary
        // rounding treats every cell alike, even on a display at negative
        // coordinates (left of or above the primary display).
        let offset = CGFloat(index) * (cellLength + gap)
        return start + offset.rounded()
    }

    /// `gap` rounded to whole points, or zero when the gaps wouldn't leave
    /// the cells any room. Negative and non-finite gaps count as zero.
    private static func wholeGap(_ gap: CGFloat, length: CGFloat, cellCount: Int) -> CGFloat {
        guard gap.isFinite, gap > 0 else { return 0 }
        let whole = gap.rounded()
        return CGFloat(cellCount - 1) * whole < length ? whole : 0
    }
}
