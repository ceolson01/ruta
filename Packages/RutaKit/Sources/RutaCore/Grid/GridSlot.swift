import CoreGraphics

/// The grid cells one window's slot covers.
///
/// Slots separate a layout's *topology* (which cells each window gets) from
/// its *geometry* (where those cells are, in points). Each ``UnevenStrategy``
/// only has to say which cells its slots cover; ``AxisDivision`` turns cells
/// into rounded edges the same way for all of them, and for snapping too.
struct GridSlot: Hashable, Sendable {
    /// The rows the slot covers, top to bottom.
    let rows: Range<Int>
    /// The columns the slot covers, counted in its row's own division
    /// (see ``columnsInRow``).
    let columns: Range<Int>
    /// How many equal columns the slot's row is split into. This is the
    /// grid's column count, except in a stretched last row, which is split
    /// among just the windows in it.
    let columnsInRow: Int
}

// Declared in an extension so that Swift still synthesizes the memberwise
// `init(rows:columns:columnsInRow:)`; an init inside the struct would hide it.
extension GridSlot {
    /// A slot covering the single cell at `row`, `column`.
    init(row: Int, column: Int, columnsInRow: Int) {
        self.init(rows: row..<(row + 1), columns: column..<(column + 1), columnsInRow: columnsInRow)
    }

    /// Whether the slot covers the cell at `row`, `column`.
    func covers(row: Int, column: Int) -> Bool {
        rows.contains(row) && columns.contains(column)
    }

    /// Where the slot sits in `area`.
    ///
    /// - Parameter rowDivision: The area's height split into the grid's rows.
    ///   Every slot shares it, so rows line up across the whole grid.
    func frame(in area: CGRect, rowDivision: AxisDivision, gap: CGFloat) -> CGRect {
        let columnDivision = AxisDivision(area.horizontalSegment, cellCount: columnsInRow, gap: gap)
        return CGRect(horizontal: columnDivision.span(of: columns), vertical: rowDivision.span(of: rows))
    }
}

extension UnevenStrategy {
    /// The slots for `count` windows in a grid of `shape`, in slot order.
    ///
    /// Slot order is reading order (left to right, then top to bottom), except
    /// that under ``focusedLarger`` the focused window's large slot comes
    /// first, because the focused window is ordered first.
    ///
    /// - Precondition: `count` is between 0 and `shape.capacity`. A shape
    ///   whose last rows would be empty is allowed: those rows stay empty.
    func slots(for count: Int, in shape: GridShape) -> [GridSlot] {
        precondition(
            (0...shape.capacity).contains(count),
            "\(count) windows don't fit a \(shape) grid")
        let leftover = shape.capacity - count
        switch self {
        case .uniform:
            return Self.uniformSlots(for: count, in: shape)
        case .stretchLastRow:
            return Self.stretchedSlots(for: count, in: shape)
        case .focusedLarger:
            guard leftover > 0 else {
                return Self.uniformSlots(for: count, in: shape)
            }
            guard let large = Self.focusedSlot(absorbing: leftover, in: shape) else {
                return Self.stretchedSlots(for: count, in: shape)
            }
            return Self.slots(around: large, in: shape)
        }
    }

    /// Equal cells, filled left to right and top to bottom.
    private static func uniformSlots(for count: Int, in shape: GridShape) -> [GridSlot] {
        (0..<count).map { index in
            GridSlot(row: index / shape.columns, column: index % shape.columns, columnsInRow: shape.columns)
        }
    }

    /// Full rows first; the windows in the last occupied row share its width.
    private static func stretchedSlots(for count: Int, in shape: GridShape) -> [GridSlot] {
        guard count > 0 else { return [] }
        let lastRow = (count - 1) / shape.columns
        let windowsInLastRow = count - lastRow * shape.columns
        let fullRows = uniformSlots(for: lastRow * shape.columns, in: shape)
        let stretchedRow = (0..<windowsInLastRow).map { column in
            GridSlot(row: lastRow, column: column, columnsInRow: windowsInLastRow)
        }
        return fullRows + stretchedRow
    }

    /// The focused window's slot: the top-left cell plus the `leftover` cells
    /// that would otherwise stay empty, so it's the largest slot in the grid.
    ///
    /// It grows down the first column when the leftover cells fit there,
    /// which gives the familiar "main and stack" layout: 3 windows in 2×2 put
    /// the focused one down the left half. When there are more leftover cells
    /// than rows below the first, it grows along the first row instead: 4
    /// windows in 2×3 put the focused one across the top. Nil when the cells
    /// fit neither way. Shapes the planner ranks never get there: they have
    /// no empty row, so fewer leftover cells than columns.
    private static func focusedSlot(absorbing leftover: Int, in shape: GridShape) -> GridSlot? {
        if leftover < shape.rows {
            return GridSlot(rows: 0..<(leftover + 1), columns: 0..<1, columnsInRow: shape.columns)
        }
        if leftover < shape.columns {
            return GridSlot(rows: 0..<1, columns: 0..<(leftover + 1), columnsInRow: shape.columns)
        }
        return nil
    }

    /// `large` first, then one slot for each cell it doesn't cover, left to
    /// right and top to bottom.
    private static func slots(around large: GridSlot, in shape: GridShape) -> [GridSlot] {
        let remaining = (0..<shape.rows).flatMap { row in
            (0..<shape.columns).compactMap { column -> GridSlot? in
                large.covers(row: row, column: column)
                    ? nil : GridSlot(row: row, column: column, columnsInRow: shape.columns)
            }
        }
        return [large] + remaining
    }
}
