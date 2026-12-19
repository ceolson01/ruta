import CoreGraphics

/// A share of one axis, counted in whole cells of an equal split: two-thirds
/// is 2 cells of 3.
///
/// Counting cells, rather than storing 0.666…, is what lets gaps line up. The
/// axis is split into `denominator` equal cells with a gap between each pair of
/// neighbors, and a window covers `numerator` neighboring cells plus the gaps
/// between them. A ⅔ window and a ⅓ window are built from the same three cells,
/// so side by side they fill the axis exactly, with one gap between them.
struct SnapFraction: Hashable, Sendable {
    /// How many cells the window covers.
    let numerator: Int
    /// How many equal cells the axis is split into.
    let denominator: Int

    static let whole = SnapFraction(numerator: 1, denominator: 1)
    static let half = SnapFraction(numerator: 1, denominator: 2)
    static let third = SnapFraction(numerator: 1, denominator: 3)
    static let twoThirds = SnapFraction(numerator: 2, denominator: 3)
}

/// Where along an axis a window sits.
enum SnapAnchor: Hashable, Sendable {
    /// Against the lower end: the left edge, or the top edge.
    case leading
    /// In the middle, for example the center third.
    case center
    /// Against the upper end: the right edge, or the bottom edge.
    case trailing
}

/// One axis's part of a snapped frame: a fraction of the axis, at an anchor.
///
/// "Left half" is the slice `½ at leading` of the x axis and `whole` of the y axis.
struct AxisSlice: Hashable, Sendable {
    let fraction: SnapFraction
    let anchor: SnapAnchor

    /// All of the axis.
    static let whole = AxisSlice(fraction: .whole, anchor: .leading)

    /// The index of the first cell the slice covers.
    ///
    /// A centered slice starts halfway into the cells it doesn't cover; that
    /// only lands on a whole cell when the leftover count is even, as it is
    /// for the center third (1 of 3 cells, 1 cell on each side).
    var firstCell: Int {
        switch anchor {
        case .leading: 0
        case .center: (fraction.denominator - fraction.numerator) / 2
        case .trailing: fraction.denominator - fraction.numerator
        }
    }
}

extension AxisSegment {
    /// The part of this segment that `slice` covers, with `gap` points between
    /// neighboring cells.
    ///
    /// For `n` cells, each cell is `(length - (n - 1) × gap) / n` long, so the
    /// cells and the gaps between them add up to exactly this segment. Cell `i`
    /// starts `i × (cell + gap)` from the lower end. A slice that covers `k`
    /// cells also covers the `k - 1` gaps inside it.
    ///
    /// A gap too big for the segment would make cells negative; they are
    /// clamped to zero length instead, so a frame never has a negative size.
    func slice(_ slice: AxisSlice, gap: CGFloat) -> AxisSegment {
        let cellCount = CGFloat(slice.fraction.denominator)
        let cellLength = max(0, (length - (cellCount - 1) * gap) / cellCount)
        let coveredCells = CGFloat(slice.fraction.numerator)
        return AxisSegment(
            lower: lower + CGFloat(slice.firstCell) * (cellLength + gap),
            length: coveredCells * cellLength + (coveredCells - 1) * gap
        )
    }
}
