import CoreGraphics

/// The grid cells one window's slot covers.
///
/// Slots separate a layout's *topology* (which cells each window gets) from
/// its *geometry* (where those cells are, in points). Each ``UnevenStrategy``
/// only has to say which cells its slots cover; ``GridAxis`` turns cells into
/// rounded edges the same way for all of them.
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

    /// Where the slot sits in `area`.
    ///
    /// - Parameter rowAxis: The grid's rows across the area's height. Every
    ///   slot shares it, so rows line up across the whole grid.
    func frame(in area: CGRect, rowAxis: GridAxis, gap: CGFloat) -> CGRect {
        let columnAxis = GridAxis(from: area.minX, to: area.maxX, cellCount: columnsInRow, gap: gap)
        let horizontal = columnAxis.span(of: columns)
        let vertical = rowAxis.span(of: rows)
        return CGRect(
            x: horizontal.lowerBound,
            y: vertical.lowerBound,
            width: horizontal.upperBound - horizontal.lowerBound,
            height: vertical.upperBound - vertical.lowerBound)
    }
}

extension UnevenStrategy {
    /// The slots for `count` windows in a grid of `shape`, in slot order.
    ///
    /// Slot order is reading order (left to right, then top to bottom), except
    /// that under ``focusedLarger`` the large slot comes first, because the
    /// focused window is ordered first.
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
            if leftover == 0 {
                return Self.uniformSlots(for: count, in: shape)
            }
            // The large slot absorbs the leftover cells by growing down the
            // first column, so it can only take as many as there are rows
            // below the first.
            if leftover < shape.rows {
                return Self.focusedSlots(spanningRows: leftover + 1, in: shape)
            }
            return Self.stretchedSlots(for: count, in: shape)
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

    /// Slot 0 is the first column's top `spannedRows` cells. The other slots
    /// take the remaining cells, left to right and top to bottom.
    private static func focusedSlots(spanningRows spannedRows: Int, in shape: GridShape) -> [GridSlot] {
        let large = GridSlot(rows: 0..<spannedRows, columns: 0..<1, columnsInRow: shape.columns)
        let remaining = (0..<shape.rows).flatMap { row in
            (0..<shape.columns).compactMap { column -> GridSlot? in
                let isUnderLargeSlot = column == 0 && row < spannedRows
                return isUnderLargeSlot ? nil : GridSlot(row: row, column: column, columnsInRow: shape.columns)
            }
        }
        return [large] + remaining
    }
}
