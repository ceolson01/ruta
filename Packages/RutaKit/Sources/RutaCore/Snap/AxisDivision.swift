import CoreGraphics

/// A segment split into equal cells, with the same gap between every pair of
/// neighbors, and every edge on a whole point.
///
/// Snapping and the smart grid both divide space this way. A left half is
/// cell 0 of the width split in two; a grid's third column is cell 2 of the
/// width split in three. Both use this one type, so the same area and gap
/// always give the same frames whichever feature asks: a left half and the
/// left slot of a 1×2 grid are identical.
///
/// ## Rounding
///
/// Windows sit on whole points, so every edge is rounded, by one set of rules:
///
/// - **The outer ends round inward**: the start up, the end down (see
///   ``AxisSegment/roundedInward()``). Rounding them any other way could put
///   a cell half a point outside the area it was given.
/// - **The gap rounds to the nearest whole point**, so every gap comes out
///   the same width.
/// - **Inner edges round to the nearest whole point, halves going up.** Each
///   *edge* is rounded, rather than each cell's length, and a cell's trailing
///   edge is the next cell's leading edge minus the gap. Cells may differ by
///   a point, but every gap is exactly ``gap`` wide and the last cell ends
///   exactly on the end of ``bounds``.
///
/// ## Gaps that don't fit
///
/// When the gaps alone would use up the whole length, they are dropped and
/// the cells touch. Windows matter more than the space between them, and a
/// cell shrunk to nothing would be no use to anyone.
struct AxisDivision: Hashable, Sendable {
    /// The segment being divided, its ends rounded inward to whole points.
    let bounds: AxisSegment
    /// How many equal cells the segment is split into. Always at least 1.
    let cellCount: Int
    /// The space between neighboring cells, in whole points. Zero when the
    /// requested gaps wouldn't leave the cells any room.
    let gap: CGFloat

    /// Splits `segment` into `cellCount` equal cells with `gap` points
    /// between neighbors.
    ///
    /// - Precondition: `cellCount` is at least 1, and `gap` is a finite number
    ///   that isn't negative. The planners validate their options before they
    ///   get here (see ``GapOptions/validated()``), so a bad gap here is a bug.
    init(_ segment: AxisSegment, cellCount: Int, gap: CGFloat) {
        precondition(cellCount > 0, "A division needs at least one cell")
        precondition(gap.isFinite && gap >= 0, "\(gap) isn't a valid gap")
        let bounds = segment.roundedInward()
        let wholeGap = AxisSegment.roundHalfUp(gap)
        self.bounds = bounds
        self.cellCount = cellCount
        self.gap = CGFloat(cellCount - 1) * wholeGap < bounds.length ? wholeGap : 0
    }

    /// The exact length of one cell, before its edges are rounded.
    ///
    /// Grid shape scoring compares these, so that a score reflects the cells
    /// the user will actually see, gaps taken out.
    var cellLength: CGFloat {
        (bounds.length - CGFloat(cellCount - 1) * gap) / CGFloat(cellCount)
    }

    /// The part of the segment that `cells` cover: from the leading edge of
    /// the first to the trailing edge of the last, including the gaps between
    /// them. A window that spans two grid rows, or a ⅔ snap, gets this.
    ///
    /// - Precondition: `cells` is a non-empty range within `0..<cellCount`.
    func span(of cells: Range<Int>) -> AxisSegment {
        precondition(
            !cells.isEmpty && cells.lowerBound >= 0 && cells.upperBound <= cellCount,
            "Cells \(cells) are outside a division of \(cellCount) cells")
        // A cell's trailing edge is the next cell's leading edge minus the
        // gap. Deriving it that way, rather than rounding it separately, is
        // what guarantees every gap is exact.
        return AxisSegment(lower: leadingEdge(of: cells.lowerBound), upper: leadingEdge(of: cells.upperBound) - gap)
    }

    /// The rounded leading edge of cell `index`.
    ///
    /// `index == cellCount` names an imaginary cell one gap past the end, so
    /// that the last real cell's trailing edge lands exactly on the end of
    /// ``bounds``.
    private func leadingEdge(of index: Int) -> CGFloat {
        guard index < cellCount else { return bounds.upper + gap }
        // The start is a whole point, so rounding the offset from it rounds
        // the edge itself, by the same rule anywhere on the desktop.
        let offset = CGFloat(index) * (cellLength + gap)
        return bounds.lower + AxisSegment.roundHalfUp(offset)
    }
}
