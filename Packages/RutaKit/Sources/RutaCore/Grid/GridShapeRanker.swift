import CoreGraphics

/// Ranks the grid shapes that could hold a number of windows, best first.
///
/// ## Candidates
///
/// A candidate shape has no empty row and no empty column. For a given column
/// count `c` that leaves exactly one row count, the fewest rows that hold
/// every window: `ceil(n / c)`. So the candidates are one shape per column
/// count from 1 to `min(n, maxColumns)`, minus those needing more than
/// `maxRows` rows. One window therefore always gets 1×1.
///
/// If no candidate fits the limits (more than `maxRows × maxColumns` windows),
/// the row limit is relaxed rather than leaving windows out: the only shape
/// offered is `maxColumns` columns with as many rows as the windows need.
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
/// area's orientation: more columns on a landscape area, more rows on a
/// portrait one. After that, fewer empty cells, then fewer columns. No two
/// candidates have the same column count, so the order is always total.
struct GridShapeRanker: Sendable {
    /// Scores closer together than this count as a tie. Mirror-image shapes
    /// (2×1 and 1×2 in a square area, say) score the same on paper but can
    /// differ in the last bits of a `Double`; the tie rules should still apply.
    static let scoreResolution = 1e-9

    let maxColumns: Int
    let maxRows: Int
    let preferredCellAspect: Double
    let emptyCellPenalty: Double
    /// Space between neighboring cells, in points.
    let gap: CGFloat

    /// Takes the ranking settings from `options`.
    ///
    /// The config file can be edited by hand, so this doesn't trust it:
    /// limits below 1 become 1, and an aspect or penalty that is negative,
    /// zero (for the aspect) or not a number falls back to its default.
    init(options: GridOptions, gap: CGFloat) {
        let defaults = GridOptions()
        maxColumns = max(1, options.maxColumns)
        maxRows = max(1, options.maxRows)
        preferredCellAspect =
            options.preferredCellAspect.isFinite && options.preferredCellAspect > 0
            ? options.preferredCellAspect : defaults.preferredCellAspect
        emptyCellPenalty =
            options.emptyCellPenalty.isFinite && options.emptyCellPenalty >= 0
            ? options.emptyCellPenalty : defaults.emptyCellPenalty
        self.gap = gap
    }

    /// Candidate shapes for `count` windows in an area of `size`, best first.
    /// Empty only when `count` is less than 1.
    func rankedShapes(count: Int, in size: CGSize) -> [GridShape] {
        guard count > 0 else { return [] }
        let candidates = candidateShapes(for: count)
        guard !candidates.isEmpty else {
            return [GridShape(rows: Self.rowsNeeded(for: count, columns: maxColumns), columns: maxColumns)]
        }
        let isLandscape = size.width >= size.height
        return
            candidates
            .map { shape in RankedShape(shape: shape, score: score(of: shape, count: count, in: size)) }
            .sorted { $0.ranksBefore($1, isLandscape: isLandscape) }
            .map(\.shape)
    }

    /// How well `shape` suits `count` windows in an area of `size`. Lower is
    /// better; infinity when the cells would have no width or height.
    func score(of shape: GridShape, count: Int, in size: CGSize) -> Double {
        let cellWidth = GridAxis(from: 0, to: size.width, cellCount: shape.columns, gap: gap).cellLength
        let cellHeight = GridAxis(from: 0, to: size.height, cellCount: shape.rows, gap: gap).cellLength
        guard cellWidth > 0, cellHeight > 0 else { return .infinity }
        let cellAspect = Double(cellWidth / cellHeight)
        let aspectMiss = abs(log(cellAspect / preferredCellAspect))
        let emptyCells = shape.capacity - count
        return aspectMiss + emptyCellPenalty * Double(emptyCells)
    }

    /// Every shape within the limits with no empty row or column.
    private func candidateShapes(for count: Int) -> [GridShape] {
        (1...min(count, maxColumns)).compactMap { columns in
            let rows = Self.rowsNeeded(for: count, columns: columns)
            return rows <= maxRows ? GridShape(rows: rows, columns: columns) : nil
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

    /// Whether this shape belongs before `other`: lower score first, then the
    /// tie rules described on ``GridShapeRanker``.
    func ranksBefore(_ other: RankedShape, isLandscape: Bool) -> Bool {
        if roundedScore != other.roundedScore {
            return roundedScore < other.roundedScore
        }
        if isLandscape, shape.columns != other.shape.columns {
            return shape.columns > other.shape.columns
        }
        if !isLandscape, shape.rows != other.shape.rows {
            return shape.rows > other.shape.rows
        }
        if shape.capacity != other.shape.capacity {
            return shape.capacity < other.shape.capacity
        }
        return shape.columns < other.shape.columns
    }
}
