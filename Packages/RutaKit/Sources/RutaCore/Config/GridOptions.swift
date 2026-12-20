/// How the smart grid chooses and fills its shape.
public struct GridOptions: Hashable, Sendable, Codable {
    /// Most columns a grid may have on a landscape or square display.
    ///
    /// On a portrait display the two limits swap: this one caps the rows and
    /// ``maxRows`` the columns. The grid follows the screen's long side, as
    /// thirds do, so a tall display gets more rows than columns instead of a
    /// row of narrow slivers. The planner applies the swap (``GridLimits``);
    /// the stored values and the settings keep the landscape meaning.
    public var maxColumns: Int
    /// Most rows a grid may have on a landscape or square display. On a
    /// portrait display it caps the columns instead; see ``maxColumns``.
    public var maxRows: Int
    /// The cell shape the grid aims for, as width ÷ height. 1.4 is a little
    /// wider than square, which suits most app windows.
    public var preferredCellAspect: Double
    /// The scoring penalty per empty cell. Higher values favor grids that fit
    /// the window count exactly over grids whose cells have a nicer shape.
    public var emptyCellPenalty: Double
    /// What to do when the window count doesn't fill the grid.
    public var unevenStrategy: UnevenStrategy
    /// The order windows fill the grid's slots in.
    public var ordering: WindowOrderingPolicy
    /// Pressing a tile hotkey again cycles to the next-best grid shape.
    public var cycleOnRepeat: Bool

    /// Options with Ruta's defaults for anything not given. The defaults are
    /// what a fresh install uses; `docs/grid-golden-table.md` shows the
    /// layouts they produce.
    ///
    /// Any values are accepted here; ``validated()`` forces them into range.
    public init(
        maxColumns: Int = 4,
        maxRows: Int = 3,
        preferredCellAspect: Double = 1.4,
        emptyCellPenalty: Double = 0.35,
        unevenStrategy: UnevenStrategy = .focusedLarger,
        ordering: WindowOrderingPolicy = .focusedFirstThenApp,
        cycleOnRepeat: Bool = true
    ) {
        self.maxColumns = maxColumns
        self.maxRows = maxRows
        self.preferredCellAspect = preferredCellAspect
        self.emptyCellPenalty = emptyCellPenalty
        self.unevenStrategy = unevenStrategy
        self.ordering = ordering
        self.cycleOnRepeat = cycleOnRepeat
    }
}

/// What the grid does with leftover cells, for example 5 windows in a 2×3 grid.
public enum UnevenStrategy: String, Hashable, Sendable, Codable, CaseIterable {
    /// The focused window takes the leftover cells, so it gets the largest
    /// slot: a taller cell down the first column when they fit there,
    /// otherwise a wider cell along the first row. Only a shape with at least
    /// as many leftover cells as rows and as columns, which the planner never
    /// chooses, falls back to ``stretchLastRow``.
    case focusedLarger = "focused-larger"
    /// The windows in the last row get wider and fill the row.
    case stretchLastRow = "stretch-last-row"
    /// Every cell has the same size; leftover cells stay empty.
    case uniform
}

/// The order windows fill grid slots in (left to right, then top to bottom).
public enum WindowOrderingPolicy: String, Hashable, Sendable, Codable, CaseIterable {
    /// The focused window takes the first slot. The rest are grouped by app
    /// (in group order for saved groups), and within an app they keep their
    /// current reading order.
    case focusedFirstThenApp = "focused-first"
    /// Windows keep their current reading order (top to bottom, left to right),
    /// so the layout changes as little as possible.
    case readingOrder = "reading-order"
}
