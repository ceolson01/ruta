import CoreGraphics
import Foundation
import Testing

@testable import RutaCore

/// Each options type validates itself; ``RutaConfig/validated()`` and the
/// planners only compose these.
@Suite("Config validation: options")
struct ConfigOptionsValidationTests {
    @Test(
        "A gap is clamped into 0...200, and one that isn't finite gets its default",
        arguments: [(-5, 0), (0, 0), (12.5, 12.5), (999, 200), (.nan, 8), (.infinity, 8), (-.infinity, 8)]
            as [(CGFloat, CGFloat)])
    func gaps(value: CGFloat, expected: CGFloat) {
        let validated = GapOptions(inner: value, screenEdge: EdgeInsets(all: value)).validated()
        #expect(validated == GapOptions(inner: expected, screenEdge: EdgeInsets(all: expected)))
    }

    @Test(
        "The cell aspect is clamped into 0.25...4, and one that isn't finite gets its default",
        arguments: [(0, 0.25), (-1.4, 0.25), (2, 2), (50, 4), (.nan, 1.4), (.infinity, 1.4)] as [(Double, Double)])
    func cellAspect(value: Double, expected: Double) {
        #expect(GridOptions(preferredCellAspect: value).validated().preferredCellAspect == expected)
    }

    @Test(
        "The empty-cell penalty is clamped into 0...5, and one that isn't finite gets its default",
        arguments: [(-1, 0), (1, 1), (50, 5), (.nan, 0.35), (-.infinity, 0.35)] as [(Double, Double)])
    func emptyCellPenalty(value: Double, expected: Double) {
        #expect(GridOptions(emptyCellPenalty: value).validated().emptyCellPenalty == expected)
    }

    @Test("Grid limits are clamped into their ranges")
    func gridLimits() {
        let low = GridOptions(maxColumns: 0, maxRows: -3).validated()
        #expect((low.maxColumns, low.maxRows) == (1, 1))
        let high = GridOptions(maxColumns: 99, maxRows: 99).validated()
        #expect((high.maxColumns, high.maxRows) == (8, 6))
    }

    @Test("Grid choices that can't be out of range are kept")
    func gridChoicesKept() {
        let options = GridOptions(unevenStrategy: .uniform, ordering: .readingOrder, cycleOnRepeat: false)
        #expect(options.validated() == options)
    }

    @Test(
        "The resize step is clamped into 1...500, and one that isn't finite gets its default",
        arguments: [(-30, 1), (0, 1), (45, 45), (9999, 500), (.nan, 30), (.infinity, 30)] as [(CGFloat, CGFloat)])
    func resizeStep(value: CGFloat, expected: CGFloat) {
        #expect(SnapOptions(resizeStep: value).validated().resizeStep == expected)
    }

    @Test("Snap choices that can't be out of range are kept")
    func snapChoicesKept() {
        let options = SnapOptions(
            cycleOnRepeat: false, snapAreas: SnapAreaOptions(isEnabled: false, enabledZones: [.leftEdge]))
        #expect(options.validated() == options)
    }

    @Test("The defaults are already valid")
    func defaultsValid() {
        #expect(GapOptions().validated() == GapOptions())
        #expect(GridOptions().validated() == GridOptions())
        #expect(SnapOptions().validated() == SnapOptions())
    }

    @Test("Validating the whole config validates each group of options the same way")
    func configComposes() {
        var config = RutaConfig.default
        config.gaps = GapOptions(inner: .nan, screenEdge: EdgeInsets(top: -1, left: 300, bottom: 4, right: .infinity))
        config.grid = GridOptions(maxColumns: 0, preferredCellAspect: .nan, emptyCellPenalty: 9)
        config.snap = SnapOptions(resizeStep: -2)
        let validated = config.validated()
        #expect(validated.gaps == config.gaps.validated())
        #expect(validated.grid == config.grid.validated())
        #expect(validated.snap == config.snap.validated())
    }
}
