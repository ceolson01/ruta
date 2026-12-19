import CoreGraphics
import Testing

@testable import RutaCore

/// Center, larger and smaller through the planner. ``SnapResizeTests`` covers
/// the resize rules themselves; these check the planner feeds them the usable
/// area and the configured step, and rounds the result.
@Suite("Snap planner: center, larger and smaller")
struct SnapPlannerWindowTests {
    /// 16:9 with 8-point gaps: usable area (8, 8, 1904, 1064).
    let scenario = SnapScenario(display: SnapFixtures.landscape, gaps: SnapFixtures.eightPointGaps)

    @Test(
        "Center keeps the window's size and centers it in the usable area",
        arguments: [
            (CGRect(x: 100, y: 100, width: 800, height: 600), CGRect(x: 560, y: 240, width: 800, height: 600)),
            // An odd size centers on a half point; both edges round the same
            // way, so the size survives.
            (CGRect(x: 0, y: 0, width: 801, height: 601), CGRect(x: 560, y: 240, width: 801, height: 601)),
            // Too wide: shrinks to the area's width, keeps its height.
            (CGRect(x: 0, y: 0, width: 3000, height: 500), CGRect(x: 8, y: 290, width: 1904, height: 500)),
            // Too big both ways: fills the area.
            (CGRect(x: -100, y: -100, width: 3000, height: 2000), CGRect(x: 8, y: 8, width: 1904, height: 1064)),
        ]
    )
    func center(window: CGRect, expected: CGRect) {
        #expect(scenario.frame(.center, window: window) == expected)
    }

    @Test("Larger pins edges to the usable area, inside the screen-edge gaps")
    func largerPinsToUsableArea() {
        let leftHalf = CGRect(x: 8, y: 8, width: 948, height: 1064)
        #expect(scenario.frame(.larger, window: leftHalf) == CGRect(x: 8, y: 8, width: 978, height: 1064))
    }

    @Test("Smaller shrinks a snapped quarter toward its corner")
    func smallerShrinksTowardCorner() {
        let bottomRight = CGRect(x: 964, y: 544, width: 948, height: 528)
        #expect(scenario.frame(.smaller, window: bottomRight) == CGRect(x: 994, y: 574, width: 918, height: 498))
    }

    @Test("Larger and smaller use the configured step")
    func configuredStep() {
        var scenario = SnapScenario(display: SnapFixtures.landscape, gaps: .none)
        scenario.options = SnapOptions(resizeStep: 50)
        let window = CGRect(x: 500, y: 300, width: 800, height: 400)
        #expect(scenario.frame(.larger, window: window) == CGRect(x: 450, y: 250, width: 900, height: 500))
        #expect(scenario.frame(.smaller, window: window) == CGRect(x: 550, y: 350, width: 700, height: 300))
    }

    @Test(
        "A step from a hand-edited config is validated before it's used",
        arguments: [
            // Negative: the smallest allowed step, 1 point, rather than
            // "larger" shrinking the window.
            (-30, CGRect(x: 499, y: 299, width: 802, height: 402)),
            // Not a number: the default 30-point step.
            (.nan, CGRect(x: 470, y: 270, width: 860, height: 460)),
            // Huge: the largest allowed step, 500 points. The left, top and
            // bottom edges stop at the area's edges.
            (1e9, CGRect(x: 0, y: 0, width: 1800, height: 1080)),
        ] as [(CGFloat, CGRect)]
    )
    func validatesStep(step: CGFloat, expected: CGRect) {
        var scenario = SnapScenario(display: SnapFixtures.landscape, gaps: .none)
        scenario.options = SnapOptions(resizeStep: step)
        #expect(scenario.planner.options == SnapOptions(resizeStep: step).validated())
        let window = CGRect(x: 500, y: 300, width: 800, height: 400)
        #expect(scenario.frame(.larger, window: window) == expected)
    }

    @Test("Gaps from a hand-edited config are validated before they're used")
    func validatesGaps() {
        let gaps = GapOptions(inner: -8, screenEdge: EdgeInsets(top: .nan, left: -5, bottom: 1e9, right: .infinity))
        let planner = SnapPlanner(gaps: gaps, options: SnapOptions())
        #expect(planner.gaps == GapOptions(inner: 0, screenEdge: EdgeInsets(top: 8, left: 0, bottom: 200, right: 8)))
    }

    @Test(
        "A window off its display's usable area is pulled back in",
        arguments: [SnapAction.center, .larger, .smaller]
    )
    func pullsBackIn(action: SnapAction) throws {
        // Overlaps the display, but hangs off its bottom-right corner.
        let window = CGRect(x: 1700, y: 900, width: 500, height: 400)
        let frame = try #require(scenario.frame(action, window: window))
        #expect(scenario.area.contains(frame))
    }
}
