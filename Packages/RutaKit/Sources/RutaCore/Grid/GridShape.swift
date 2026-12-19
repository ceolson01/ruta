/// A grid's dimensions: so many rows of so many columns.
public struct GridShape: Hashable, Sendable, Codable, CustomStringConvertible {
    public let rows: Int
    public let columns: Int

    public init(rows: Int, columns: Int) {
        precondition(rows > 0 && columns > 0, "A grid needs at least one row and one column")
        self.rows = rows
        self.columns = columns
    }

    /// How many cells the grid has.
    public var capacity: Int { rows * columns }

    public var description: String { "\(rows)×\(columns)" }
}

/// A grid layout for a set of windows, as produced by ``GridPlanner``.
public struct TilePlan: Hashable, Sendable {
    /// Where each window goes.
    public let layout: LayoutPlan
    /// The shape that was used.
    public let shape: GridShape
    /// Which ranked shape was used, starting at 0 for the best one.
    public let variant: Int
    /// How many ranked shapes there are to cycle through.
    public let variantCount: Int

    public init(layout: LayoutPlan, shape: GridShape, variant: Int, variantCount: Int) {
        self.layout = layout
        self.shape = shape
        self.variant = variant
        self.variantCount = variantCount
    }
}
