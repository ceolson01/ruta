import Foundation

/// Where Ruta should put windows, worked out independently of Ruta.
///
/// This is a second, simpler implementation of the layout arithmetic, on
/// purpose: if the harness called the app's own planner it would agree with it
/// even when the planner is wrong. It doesn't round to whole points the way
/// the app does, so comparisons allow ``Rect/tolerance``.
public enum ExpectedLayout {
    /// The frames a smart grid of `shape` gives `windowCount` windows.
    ///
    /// With cells left over (5 windows in 2×3), the focused window takes them
    /// over, as `docs/grid-golden-table.md` describes: down the first column
    /// when they fit there, along the first row otherwise.
    ///
    /// - Parameters:
    ///   - area: The display's visible frame less the screen-edge gaps.
    /// - Returns: Nil when the shape can't hold the windows, or leaves more
    ///   cells over than the focused window can absorb. Ruta handles that
    ///   case differently, and a shape it picks never gets there.
    public static func grid(shape: Dump.Shape, windowCount: Int, in area: Rect, innerGap: Double) -> Grid? {
        let leftover = shape.rows * shape.columns - windowCount
        guard leftover >= 0 else { return nil }

        let rows = Axis(start: area.minY, length: area.height, count: shape.rows, gap: innerGap)
        let columns = Axis(start: area.minX, length: area.width, count: shape.columns, gap: innerGap)
        func cell(row: Int, column: Int) -> Rect {
            Rect(
                x: columns.start(of: column), y: rows.start(of: row),
                width: columns.cellLength, height: rows.cellLength)
        }
        func allCells(except covered: (Int, Int) -> Bool) -> [Rect] {
            (0..<shape.rows).flatMap { row in
                (0..<shape.columns).compactMap { column in
                    covered(row, column) ? nil : cell(row: row, column: column)
                }
            }
        }

        if leftover == 0 {
            return Grid(cells: allCells { _, _ in false }, focusedCell: nil)
        }
        if leftover < shape.rows {
            let last = leftover
            let focused = Rect(
                x: columns.start(of: 0), y: rows.start(of: 0),
                width: columns.cellLength, height: rows.end(of: last) - rows.start(of: 0))
            return Grid(cells: [focused] + allCells { row, column in column == 0 && row <= last }, focusedCell: focused)
        }
        if leftover < shape.columns {
            let last = leftover
            let focused = Rect(
                x: columns.start(of: 0), y: rows.start(of: 0),
                width: columns.end(of: last) - columns.start(of: 0), height: rows.cellLength)
            return Grid(cells: [focused] + allCells { row, column in row == 0 && column <= last }, focusedCell: focused)
        }
        return nil
    }

    /// The left half of `area` with `innerGap` between the halves. The gap
    /// belongs to the pair of halves, so each gives up the same share, as for
    /// a 1×2 grid's left cell.
    public static func leftHalf(in area: Rect, innerGap: Double) -> Rect {
        Rect(x: area.minX, y: area.minY, width: (area.width - innerGap) / 2, height: area.height)
    }

    /// A grid's frames: one per window, with the focused window's slot named
    /// when it's larger than the rest.
    public struct Grid: Sendable {
        /// One frame per window, the enlarged one included.
        public let cells: [Rect]
        /// The focused window's slot, when windows leave cells over.
        public let focusedCell: Rect?
    }

    /// A length split into equal cells with a gap between neighbours.
    private struct Axis {
        let start: Double
        let length: Double
        let count: Int
        let gap: Double

        var cellLength: Double { (length - Double(count - 1) * gap) / Double(count) }
        func start(of index: Int) -> Double { start + Double(index) * (cellLength + gap) }
        func end(of index: Int) -> Double { start(of: index) + cellLength }
    }
}
