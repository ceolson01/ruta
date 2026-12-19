import RutaCore

extension SnapZone {
    /// Where the zone sits in the 3 × 3 diagram of a screen: row and column,
    /// from the top left. The center cell and the bottom middle have no zone.
    var diagramPosition: (row: Int, column: Int) {
        switch self {
        case .topLeftCorner: (0, 0)
        case .topEdge: (0, 1)
        case .topRightCorner: (0, 2)
        case .leftEdge: (1, 0)
        case .rightEdge: (1, 2)
        case .bottomLeftCorner: (2, 0)
        case .bottomRightCorner: (2, 2)
        }
    }

    /// The zone at `row`, `column` of the diagram, if there is one.
    static func at(row: Int, column: Int) -> SnapZone? {
        allCases.first { $0.diagramPosition == (row, column) }
    }
}
