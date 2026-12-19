import CoreGraphics
import Testing

@testable import RutaCore

/// Which cells each slot covers, per strategy. The frame tests below check
/// where those cells end up in points.
@Suite("Grid slots")
struct GridSlotTests {
    /// Single-cell slots in a grid whose rows all have `columns` columns.
    func cells(_ list: [(Int, Int)], columns: Int) -> [GridSlot] {
        list.map { GridSlot(row: $0.0, column: $0.1, columnsInRow: columns) }
    }

    let twoByThree = GridShape(rows: 2, columns: 3)

    @Test("No windows means no slots", arguments: UnevenStrategy.allCases)
    func empty(strategy: UnevenStrategy) {
        #expect(strategy.slots(for: 0, in: twoByThree).isEmpty)
    }

    @Test("A full grid is the same under every strategy", arguments: UnevenStrategy.allCases)
    func fullGrid(strategy: UnevenStrategy) {
        let expected = cells([(0, 0), (0, 1), (0, 2), (1, 0), (1, 1), (1, 2)], columns: 3)
        #expect(strategy.slots(for: 6, in: twoByThree) == expected)
    }

    @Test("Uniform fills reading order and leaves the leftover cell empty")
    func uniform() {
        let expected = cells([(0, 0), (0, 1), (0, 2), (1, 0), (1, 1)], columns: 3)
        #expect(UnevenStrategy.uniform.slots(for: 5, in: twoByThree) == expected)
    }

    @Test("Stretch last row splits the last row among the windows in it")
    func stretchLastRow() {
        let expected = cells([(0, 0), (0, 1), (0, 2)], columns: 3) + cells([(1, 0), (1, 1)], columns: 2)
        #expect(UnevenStrategy.stretchLastRow.slots(for: 5, in: twoByThree) == expected)
    }

    @Test("Focused larger: slot 0 grows down the first column over the leftover cell")
    func focusedLarger() {
        let large = GridSlot(rows: 0..<2, columns: 0..<1, columnsInRow: 3)
        let others = cells([(0, 1), (0, 2), (1, 1), (1, 2)], columns: 3)
        #expect(UnevenStrategy.focusedLarger.slots(for: 5, in: twoByThree) == [large] + others)
    }

    @Test("Focused larger with two leftover cells spans three rows")
    func focusedLargerTwoLeftover() {
        let shape = GridShape(rows: 3, columns: 4)
        let slots = UnevenStrategy.focusedLarger.slots(for: 10, in: shape)
        #expect(slots.first == GridSlot(rows: 0..<3, columns: 0..<1, columnsInRow: 4))
        let others = cells([(0, 1), (0, 2), (0, 3), (1, 1), (1, 2), (1, 3), (2, 1), (2, 2), (2, 3)], columns: 4)
        #expect(Array(slots.dropFirst()) == others)
    }

    @Test("Focused larger skips only the cells it covers")
    func focusedLargerPartialColumn() {
        // 8 windows in 3×3: slot 0 takes two rows, the cell below it is free.
        let slots = UnevenStrategy.focusedLarger.slots(for: 8, in: GridShape(rows: 3, columns: 3))
        #expect(slots.first == GridSlot(rows: 0..<2, columns: 0..<1, columnsInRow: 3))
        let others = cells([(0, 1), (0, 2), (1, 1), (1, 2), (2, 0), (2, 1), (2, 2)], columns: 3)
        #expect(Array(slots.dropFirst()) == others)
    }

    @Test(
        "Focused larger falls back to stretching when the leftover cells don't fit in a column",
        arguments: [
            (GridShape(rows: 2, columns: 4), 6), (GridShape(rows: 2, columns: 3), 4),
            (GridShape(rows: 3, columns: 4), 9),
        ])
    func focusedLargerFallback(shape: GridShape, count: Int) {
        #expect(
            UnevenStrategy.focusedLarger.slots(for: count, in: shape)
                == UnevenStrategy.stretchLastRow.slots(for: count, in: shape))
    }

    @Test(
        "Every strategy gives exactly one slot per window",
        arguments: UnevenStrategy.allCases,
        [GridShape(rows: 1, columns: 1), GridShape(rows: 2, columns: 3), GridShape(rows: 3, columns: 4)])
    func slotCount(strategy: UnevenStrategy, shape: GridShape) {
        for count in 0...shape.capacity {
            #expect(strategy.slots(for: count, in: shape).count == count)
        }
    }
}

@Suite("Grid slot frames")
struct GridSlotFrameTests {
    @Test("Uniform cells keep exactly the gap between neighbors")
    func uniformFrames() {
        let planner = GridPlanner(options: GridOptions(unevenStrategy: .uniform), innerGap: 8)
        let frames = planner.slotFrames(
            shape: GridShape(rows: 2, columns: 2), count: 3, in: CGRect(x: 0, y: 0, width: 1000, height: 808))
        #expect(
            frames == [
                CGRect(x: 0, y: 0, width: 496, height: 400),
                CGRect(x: 504, y: 0, width: 496, height: 400),
                CGRect(x: 0, y: 408, width: 496, height: 400),
            ])
    }

    @Test("Five windows on a large display: the focused slot is two rows tall")
    func focusedLargerOnLargeDisplay() {
        let planner = GridFixtures.defaultPlanner()
        let frames = planner.slotFrames(
            shape: GridShape(rows: 2, columns: 3), count: 5, in: GridFixtures.largeDisplayArea)
        // Columns of 3344 points minus two gaps don't divide evenly, so the
        // middle column is a point wider. Every gap is still exactly 8.
        #expect(
            frames == [
                CGRect(x: 8, y: 8, width: 1109, height: 1874),
                CGRect(x: 1125, y: 8, width: 1110, height: 933),
                CGRect(x: 2243, y: 8, width: 1109, height: 933),
                CGRect(x: 1125, y: 949, width: 1110, height: 933),
                CGRect(x: 2243, y: 949, width: 1109, height: 933),
            ])
    }

    @Test("A stretched last row splits the full width among its windows")
    func stretchedFrames() {
        let planner = GridPlanner(options: GridOptions(unevenStrategy: .stretchLastRow), innerGap: 0)
        let frames = planner.slotFrames(
            shape: GridShape(rows: 2, columns: 3), count: 4, in: CGRect(x: 0, y: 0, width: 1000, height: 500))
        #expect(
            frames == [
                CGRect(x: 0, y: 0, width: 333, height: 250),
                CGRect(x: 333, y: 0, width: 334, height: 250),
                CGRect(x: 667, y: 0, width: 333, height: 250),
                CGRect(x: 0, y: 250, width: 1000, height: 250),
            ])
    }

    @Test("A fractional area gives whole-point frames inside it", arguments: UnevenStrategy.allCases)
    func fractionalArea(strategy: UnevenStrategy) {
        let area = CGRect(x: 0.5, y: 24.25, width: 1511.3, height: 957.6)
        let planner = GridPlanner(options: GridOptions(unevenStrategy: strategy), innerGap: 8)
        let frames = planner.slotFrames(shape: GridShape(rows: 2, columns: 3), count: 5, in: area)
        #expect(frames.count == 5)
        for frame in frames {
            #expect(GridFixtures.hasWholePointEdges(frame))
            #expect(area.contains(frame))
        }
        #expect(GridFixtures.areSeparated(frames, by: 8))
    }

    @Test("An area on a display left of and above the primary works the same", arguments: UnevenStrategy.allCases)
    func negativeOrigin(strategy: UnevenStrategy) {
        let planner = GridPlanner(options: GridOptions(unevenStrategy: strategy), innerGap: 8)
        let shape = GridShape(rows: 2, columns: 3)
        let atOrigin = planner.slotFrames(shape: shape, count: 5, in: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        let shifted = planner.slotFrames(
            shape: shape, count: 5, in: CGRect(x: -1920, y: -1080, width: 1920, height: 1080))
        #expect(shifted == atOrigin.map { $0.offsetBy(dx: -1920, dy: -1080) })
    }
}
