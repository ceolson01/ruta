import CoreGraphics
import Foundation
import Testing

@testable import RutaCore

@Suite("Grid shape ranking")
struct GridShapeRankingTests {
    let wide = CGSize(width: 1920, height: 1080)

    func shapes(_ list: [(Int, Int)]) -> [GridShape] {
        list.map { GridShape(rows: $0.0, columns: $0.1) }
    }

    @Test("No windows means no shapes", arguments: [0, -1])
    func noWindows(count: Int) {
        #expect(GridFixtures.defaultPlanner().rankedShapes(count: count, in: wide).isEmpty)
    }

    @Test(
        "One window always gets the whole area, whatever its shape",
        arguments: [
            CGSize(width: 1920, height: 1080), CGSize(width: 1080, height: 1920),
            CGSize(width: 10_000, height: 300), CGSize(width: 300, height: 10_000),
        ])
    func singleWindow(size: CGSize) {
        #expect(GridFixtures.defaultPlanner().rankedShapes(count: 1, in: size) == [GridShape(rows: 1, columns: 1)])
    }

    @Test("Candidates have no empty row or column and stay within the limits")
    func candidates() {
        let planner = GridFixtures.defaultPlanner()
        for count in 1...12 {
            let ranked = planner.rankedShapes(count: count, in: wide)
            #expect(!ranked.isEmpty)
            #expect(Set(ranked).count == ranked.count, "No shape is offered twice")
            for shape in ranked {
                #expect(shape.capacity >= count)
                #expect((shape.rows - 1) * shape.columns < count, "\(shape) has an empty row for \(count)")
                #expect(shape.columns <= count, "\(shape) has an empty column for \(count)")
                #expect(shape.rows <= 3 && shape.columns <= 4)
            }
        }
    }

    @Test("Five windows can go 2×3, 3×2 or 2×4, and nothing else within the defaults")
    func fiveWindowCandidates() {
        let ranked = GridFixtures.defaultPlanner().rankedShapes(count: 5, in: wide)
        // 1 column would need 5 rows (over the limit of 3); 5 columns is over the limit of 4.
        #expect(Set(ranked) == Set(shapes([(2, 3), (3, 2), (2, 4)])))
    }

    @Test(
        "Too many windows for the limits relaxes the rows, never dropping a window",
        arguments: [(13, 4, 4), (16, 4, 4), (17, 5, 4), (40, 10, 4)])
    func relaxedRows(count: Int, rows: Int, columns: Int) {
        #expect(
            GridFixtures.defaultPlanner().rankedShapes(count: count, in: wide)
                == [GridShape(rows: rows, columns: columns)])
    }

    @Test("Relaxing uses the configured column limit")
    func relaxedCustomLimits() {
        let planner = GridFixtures.defaultPlanner {
            $0.maxColumns = 2
            $0.maxRows = 2
        }
        #expect(planner.rankedShapes(count: 5, in: wide) == [GridShape(rows: 3, columns: 2)])
    }

    @Test("The score is the log distance from the preferred aspect plus the empty-cell penalty")
    func scoreFormula() {
        let ranker = GridShapeRanker(options: GridOptions(), gap: 8)
        // 2×3 for 5 windows in 1000×600: cells are (1000 - 16) / 3 wide and
        // (600 - 8) / 2 tall, and one cell is empty.
        let cellAspect = Double((1000.0 - 16) / 3) / Double((600.0 - 8) / 2)
        let expected = abs(log(cellAspect / 1.4)) + 0.35
        let actual = ranker.score(of: GridShape(rows: 2, columns: 3), count: 5, in: CGSize(width: 1000, height: 600))
        #expect(abs(actual - expected) < 1e-12)
    }

    @Test("Cells with no width or height score infinitely badly")
    func degenerateScore() {
        let ranker = GridShapeRanker(options: GridOptions(), gap: 8)
        #expect(
            ranker.score(of: GridShape(rows: 1, columns: 2), count: 2, in: CGSize(width: 0, height: 500)) == .infinity)
    }

    @Test("A zero-size area still offers shapes instead of failing")
    func zeroSizeArea() {
        let ranked = GridFixtures.defaultPlanner().rankedShapes(count: 4, in: .zero)
        // Every score is infinite, so the tie rules order them: a square
        // counts as landscape, so more columns come first.
        #expect(ranked == shapes([(1, 4), (2, 3), (2, 2)]))
    }

    // MARK: - Ties

    @Test("Tied on a landscape area, the shape with more columns wins")
    func landscapeTie() {
        // In 2000×1000 with no gap, 1×2 has square cells and 2×1 has 4:1
        // cells. With a preferred aspect of 2 they're equally far from it.
        let planner = GridPlanner(options: GridOptions(preferredCellAspect: 2), innerGap: 0)
        #expect(planner.rankedShapes(count: 2, in: CGSize(width: 2000, height: 1000)) == shapes([(1, 2), (2, 1)]))
    }

    @Test("Tied on a portrait area, the shape with more rows wins")
    func portraitTie() {
        // In 1000×2000, 1×2 has 1:4 cells and 2×1 square ones: a tie at 0.5.
        let planner = GridPlanner(options: GridOptions(preferredCellAspect: 0.5), innerGap: 0)
        #expect(planner.rankedShapes(count: 2, in: CGSize(width: 1000, height: 2000)) == shapes([(2, 1), (1, 2)]))
    }

    @Test("Mirror-image shapes tie even with gaps, despite floating-point noise")
    func gappedTie() {
        // A square area with a preferred aspect of 1: 1×2 and 2×1 have cells
        // that are exact reciprocals, so their scores are equal on paper.
        let planner = GridPlanner(options: GridOptions(preferredCellAspect: 1), innerGap: 8)
        #expect(planner.rankedShapes(count: 2, in: CGSize(width: 1000, height: 1000)) == shapes([(1, 2), (2, 1)]))
    }

    @Test("When orientation can't break a tie, fewer empty cells wins")
    func finalTiebreak() {
        // In 1000×2000 with no gap and penalty 0, 2×3 cells are 1:3 and 2×4
        // cells are 1:4. A preferred aspect of 1/√12 sits exactly between
        // them (in log terms), and both have 2 rows, so orientation can't
        // decide. 2×3 has fewer empty cells for 5 windows. The area is
        // portrait, so the limits swap: 3 "columns" and 4 "rows" allow at
        // most 4 columns and 3 rows here, which lets 2×4 compete.
        let options = GridOptions(
            maxColumns: 3, maxRows: 4, preferredCellAspect: 1 / 12.0.squareRoot(), emptyCellPenalty: 0)
        let planner = GridPlanner(options: options, innerGap: 0)
        #expect(
            planner.rankedShapes(count: 5, in: CGSize(width: 1000, height: 2000)) == shapes([(2, 3), (2, 4), (3, 2)]))
    }

    // MARK: - Orientation

    /// A 27-inch display turned on its side.
    let portrait = CGSize(width: 1440, height: 2560)
    /// A square display: landscape, by the tie rule.
    let square = CGSize(width: 2560, height: 2560)

    @Test("On a portrait area the limits swap: 10 windows go 4×3, never 3×4")
    func portraitSwapsLimits() {
        let planner = GridFixtures.defaultPlanner()
        #expect(planner.rankedShapes(count: 10, in: portrait) == shapes([(4, 3)]))
        // On a landscape area the same count goes the other way.
        #expect(planner.rankedShapes(count: 10, in: wide) == shapes([(3, 4)]))
    }

    @Test("On a portrait area no shape has more than 3 columns or 4 rows", arguments: 1...12)
    func portraitLimits(count: Int) {
        let ranked = GridFixtures.defaultPlanner().rankedShapes(count: count, in: portrait)
        #expect(!ranked.isEmpty)
        for shape in ranked {
            #expect(shape.columns <= 3 && shape.rows <= 4, "\(shape) for \(count) windows")
        }
    }

    @Test("A portrait area uses shapes a landscape one can't, such as 4 rows of 1")
    func portraitOnlyShapes() {
        let planner = GridFixtures.defaultPlanner()
        #expect(planner.rankedShapes(count: 4, in: portrait).contains(GridShape(rows: 4, columns: 1)))
        #expect(!planner.rankedShapes(count: 4, in: wide).contains(GridShape(rows: 4, columns: 1)))
    }

    @Test("A square area keeps the limits as named", arguments: 1...12)
    func squareKeepsLimits(count: Int) {
        for shape in GridFixtures.defaultPlanner().rankedShapes(count: count, in: square) {
            #expect(shape.columns <= 4 && shape.rows <= 3, "\(shape) for \(count) windows")
        }
    }

    @Test("A square area fits 12 windows as 3×4, as a landscape one does")
    func squareTwelve() {
        #expect(GridFixtures.defaultPlanner().rankedShapes(count: 12, in: square) == shapes([(3, 4)]))
    }

    @Test("Custom limits swap the same way")
    func portraitCustomLimits() {
        let planner = GridFixtures.defaultPlanner {
            $0.maxColumns = 6
            $0.maxRows = 2
        }
        // Landscape: at most 2 rows. Portrait: at most 2 columns.
        #expect(Set(planner.rankedShapes(count: 5, in: wide)) == Set(shapes([(2, 3), (2, 4), (1, 5)])))
        #expect(Set(planner.rankedShapes(count: 5, in: portrait)) == Set(shapes([(5, 1), (3, 2)])))
    }

    @Test(
        "Past the limits on a portrait area, rows grow under the swapped column limit",
        arguments: [(13, 5, 3), (15, 5, 3), (16, 6, 3), (40, 14, 3)])
    func portraitRelaxedRows(count: Int, rows: Int, columns: Int) {
        #expect(
            GridFixtures.defaultPlanner().rankedShapes(count: count, in: portrait)
                == [GridShape(rows: rows, columns: columns)])
    }

    @Test(
        "The limits follow the orientation",
        arguments: [(1440, 2560, 3, 4), (2560, 2880, 3, 4), (2560, 1440, 4, 3), (2000, 2000, 4, 3)]
            as [(CGFloat, CGFloat, Int, Int)])
    func limitsFollowOrientation(width: CGFloat, height: CGFloat, columns: Int, rows: Int) {
        let limits = GridLimits(GridOptions(), for: DisplayOrientation(of: CGSize(width: width, height: height)))
        #expect(limits.columns == columns)
        #expect(limits.rows == rows)
    }

    // MARK: - Hand-edited options

    @Test("Limits below 1 are treated as 1")
    func clampedLimits() {
        let planner = GridFixtures.defaultPlanner {
            $0.maxColumns = 0
            $0.maxRows = -3
        }
        #expect(planner.rankedShapes(count: 3, in: wide) == [GridShape(rows: 3, columns: 1)])
    }

    @Test(
        "The planner validates its options, so it ranks exactly as validated options would",
        arguments: [
            GridOptions(preferredCellAspect: 0), GridOptions(preferredCellAspect: -1.4),
            GridOptions(preferredCellAspect: .nan), GridOptions(preferredCellAspect: .infinity),
            GridOptions(emptyCellPenalty: -1), GridOptions(emptyCellPenalty: .nan),
            GridOptions(maxColumns: 99, maxRows: 0),
        ])
    func validatesOptions(options: GridOptions) {
        let planner = GridPlanner(options: options, innerGap: 8)
        #expect(planner.options == options.validated())
        let validated = GridPlanner(options: options.validated(), innerGap: 8)
        for count in 1...12 {
            #expect(planner.rankedShapes(count: count, in: wide) == validated.rankedShapes(count: count, in: wide))
        }
    }

    @Test(
        "The planner validates its inner gap the way a config's gaps are validated",
        arguments: [(-8, 0), (.nan, 8), (.infinity, 8), (999, 200), (12, 12)] as [(CGFloat, CGFloat)])
    func validatesInnerGap(requested: CGFloat, used: CGFloat) {
        #expect(GridPlanner(options: GridOptions(), innerGap: requested).innerGap == used)
        #expect(GapOptions(inner: requested).validated().inner == used)
    }
}
