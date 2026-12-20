import CoreGraphics

/// Ranks the grid shapes that could hold a number of windows, best first.
///
/// It takes two things about where the windows go, for different jobs:
///
/// - The **area**'s size scores each shape, because the area is what the
///   windows really share: a cell's aspect is measured in it.
/// - The **display's orientation** (``DisplayOrientation/init(of:)``, from
///   its full frame) sets the limits and breaks ties. It describes the
///   screen, not the space the Dock left on it, so it can't be read off the
///   area: a square display with the Dock down one side has an area taller
///   than wide, but it is landscape, as snapping also sees it.
///
/// ## Limits
///
/// ``GridOptions/maxColumns`` and ``GridOptions/maxRows`` are named for a
/// landscape display. They apply as named on a landscape or square display
/// and swap on a portrait one (``GridLimits``), so the grid follows the
/// screen's long side the way thirds do: 10 windows on a portrait display get
/// 4 rows of 3, not 3 rows of 4 slivers. Below, "the column limit" and "the
/// row limit" are the limits after that swap.
///
/// ## Candidates
///
/// A candidate shape has no empty row and no empty column. For a given column
/// count `c` that leaves exactly one row count, the fewest rows that hold
/// every window: `ceil(n / c)`. So the candidates are one shape per column
/// count from 1 to `min(n, column limit)`, minus those needing more rows than
/// the row limit. One window therefore always gets 1×1.
///
/// If no candidate fits the limits (more than `maxRows × maxColumns` windows),
/// the row limit is relaxed rather than leaving windows out: the only shape
/// offered has as many columns as the column limit allows and as many rows as
/// the windows need. On a portrait display that grows the grid down its long
/// side.
///
/// ## Score
///
/// Lower is better:
///
///     |ln(cellAspect ÷ preferredCellAspect)| + emptyCellPenalty × emptyCells
///
/// `cellAspect` is a cell's width ÷ height after the gaps are taken out, so it
/// describes the windows the user will actually see. Comparing aspects with a
/// logarithm makes "twice as wide as preferred" exactly as bad as "twice as
/// tall", which a plain difference would not.
///
/// ## Ties
///
/// Equal scores (within ``scoreResolution``) go to the shape that follows the
/// display's orientation, the same one that sets the limits: more columns on
/// a landscape display, more rows on a portrait one. After that, fewer empty
/// cells, then fewer columns. No two candidates have the same column count,
/// so the order is always total.
struct GridShapeRanker: Sendable {
    /// Scores closer together than this count as a tie. Mirror-image shapes
    /// (2×1 and 1×2 in a square area, say) score the same on paper but can
    /// differ in the last bits of a `Double`; the tie rules should still apply.
    static let scoreResolution = 1e-9

    /// The ranking settings: limits, preferred aspect and empty-cell penalty.
    /// Already validated by ``GridPlanner``, so this type doesn't second-guess
    /// them (``GridOptions/validated()`` is the one place that does). The
    /// limits are as the user set them; ``rankedShapes(count:in:orientation:)``
    /// fits them to each display.
    let options: GridOptions
    /// Space between neighboring cells, in points.
    let gap: CGFloat

    /// Candidate shapes for `count` windows in an area of `size` on a display
    /// with `orientation`, best first. Empty only when `count` is less than 1.
    func rankedShapes(count: Int, in size: CGSize, orientation: DisplayOrientation) -> [GridShape] {
        guard count > 0 else { return [] }
        let limits = GridLimits(options, for: orientation)
        let candidates = candidateShapes(for: count, within: limits)
        guard !candidates.isEmpty else {
            let columns = limits.columns
            return [GridShape(rows: Self.rowsNeeded(for: count, columns: columns), columns: columns)]
        }
        return
            candidates
            .map { shape in RankedShape(shape: shape, score: score(of: shape, count: count, in: size)) }
            .sorted { $0.ranksBefore($1, in: orientation) }
            .map(\.shape)
    }

    /// How well `shape` suits `count` windows in an area of `size`. Lower is
    /// better; infinity when the cells would have no width or height.
    func score(of shape: GridShape, count: Int, in size: CGSize) -> Double {
        let cellWidth = cellLength(dividing: size.width, into: shape.columns)
        let cellHeight = cellLength(dividing: size.height, into: shape.rows)
        guard cellWidth > 0, cellHeight > 0 else { return .infinity }
        let cellAspect = Double(cellWidth / cellHeight)
        let aspectMiss = abs(log(cellAspect / options.preferredCellAspect))
        let emptyCells = shape.capacity - count
        return aspectMiss + options.emptyCellPenalty * Double(emptyCells)
    }

    /// How long each of `cellCount` cells is when `length` points are split
    /// the way ``GridPlanner`` will split them, gaps taken out.
    private func cellLength(dividing length: CGFloat, into cellCount: Int) -> CGFloat {
        AxisDivision(AxisSegment(lower: 0, length: length), cellCount: cellCount, gap: gap).cellLength
    }

    /// Every shape within `limits` with no empty row or column.
    private func candidateShapes(for count: Int, within limits: GridLimits) -> [GridShape] {
        (1...min(count, limits.columns)).compactMap { columns in
            let rows = Self.rowsNeeded(for: count, columns: columns)
            return rows <= limits.rows ? GridShape(rows: rows, columns: columns) : nil
        }
    }

    /// The fewest rows of `columns` cells that hold `count` windows:
    /// `ceil(count / columns)`, in integer arithmetic.
    private static func rowsNeeded(for count: Int, columns: Int) -> Int {
        (count + columns - 1) / columns
    }
}

/// A candidate shape with its score, for sorting.
private struct RankedShape {
    let shape: GridShape
    /// The score as a whole number of ``GridShapeRanker/scoreResolution``
    /// steps. Rounding, rather than comparing with a tolerance, keeps "is tied
    /// with" transitive, which `sorted(by:)` requires of its predicate.
    let roundedScore: Double

    init(shape: GridShape, score: Double) {
        self.shape = shape
        roundedScore = (score / GridShapeRanker.scoreResolution).rounded()
    }

    /// Whether this shape belongs before `other` on a display with
    /// `orientation`: lower score first, then the tie rules described on
    /// ``GridShapeRanker``.
    func ranksBefore(_ other: RankedShape, in orientation: DisplayOrientation) -> Bool {
        if roundedScore != other.roundedScore {
            return roundedScore < other.roundedScore
        }
        if orientation == .landscape, shape.columns != other.shape.columns {
            return shape.columns > other.shape.columns
        }
        if orientation == .portrait, shape.rows != other.shape.rows {
            return shape.rows > other.shape.rows
        }
        if shape.capacity != other.shape.capacity {
            return shape.capacity < other.shape.capacity
        }
        return shape.columns < other.shape.columns
    }
}
