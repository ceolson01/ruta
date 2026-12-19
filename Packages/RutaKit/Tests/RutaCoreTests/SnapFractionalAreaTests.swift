import CoreGraphics
import Testing

@testable import RutaCore

/// A screen-edge gap of 7.5 points leaves the usable area on half points. The
/// planner promises every frame stays inside the usable area, so frames have
/// to round *into* it rather than to the nearest point.
@Suite("Snap planner: fractional usable areas")
struct SnapFractionalAreaTests {
    static let gaps = GapOptions(inner: 8, screenEdge: EdgeInsets(all: 7.5))

    /// The laptop's usable area is 7.5...1504.5 across and 40.5...974.5 down,
    /// so its whole-point interior is (8, 41, 1496, 933).
    static let laptopArea = SnapFixtures.laptop.usableFrame(gaps: gaps)

    /// A 1080p display left of the laptop, so "next" and "previous" have
    /// somewhere to go.
    static let external = Display(
        id: DisplayID(rawValue: 40), name: "External",
        frame: CGRect(x: -1920, y: -98, width: 1920, height: 1080),
        visibleFrame: CGRect(x: -1920, y: -98, width: 1920, height: 1080),
        isPrimary: false)

    static let windows: [CGRect] = [
        // Floating, off whole points.
        CGRect(x: 101.3, y: 177.7, width: 640.4, height: 480.6),
        // Exactly the fractional usable area, as a window maximized by
        // something that doesn't round inward might be.
        laptopArea,
        // Bigger than the area, hanging off it.
        CGRect(x: -20.5, y: 20.5, width: 1600.5, height: 1000.5),
    ]

    let planner = SnapPlanner(gaps: Self.gaps, options: SnapOptions())
    let layout = ScreenLayout(displays: [SnapFixtures.laptop, Self.external])

    @Test(
        "Every action lands on whole points inside the usable area it targets",
        arguments: SnapAction.allCases, windows)
    func staysInside(action: SnapAction, window: CGRect) throws {
        for variant in 0..<planner.variantCount(for: action) {
            let frame = try #require(planner.frame(for: action, variant: variant, window: window, layout: layout))
            let display = try #require(layout.display(for: frame))
            #expect(display.usableFrame(gaps: Self.gaps).contains(frame), "\(action) variant \(variant): \(frame)")
            #expect(SnapFixtures.isOnWholePoints(frame))
        }
    }

    @Test("Maximize fills the whole points inside the usable area, and no more")
    func maximize() {
        let frame = planner.frame(for: .maximize, variant: 0, window: Self.windows[0], layout: layout)
        #expect(frame == CGRect(x: 8, y: 41, width: 1496, height: 933))
    }

    @Test("Larger on a window filling the fractional area keeps it inside")
    func largerOnFullWindow() {
        let frame = planner.frame(for: .larger, variant: 0, window: Self.laptopArea, layout: layout)
        #expect(frame == CGRect(x: 8, y: 41, width: 1496, height: 933))
    }
}

/// Snapping and the smart grid divide the area with the same type, so the same
/// area and gap must give identical frames, whichever feature places them.
@Suite("Snap and grid agree")
struct SnapGridAgreementTests {
    static let scenarios: [SnapScenario] = [SnapFixtures.landscape, SnapFixtures.laptop, SnapFixtures.portrait]
        .flatMap { display in
            [
                GapOptions.none,
                SnapFixtures.eightPointGaps,
                // Half-point screen edges and an inner gap that rounds.
                GapOptions(inner: 7.6, screenEdge: EdgeInsets(top: 7.5, left: 7.5, bottom: 0.5, right: 12.25)),
            ].map { SnapScenario(display: display, gaps: $0) }
        }

    func gridFrames(_ shape: GridShape, in scenario: SnapScenario) -> [CGRect?] {
        let grid = GridPlanner(options: GridOptions(), innerGap: scenario.gaps.inner)
        return grid.slotFrames(shape: shape, count: shape.capacity, in: scenario.area)
    }

    func snapFrames(_ actions: [SnapAction], in scenario: SnapScenario) -> [CGRect?] {
        actions.map { scenario.frame($0) }
    }

    @Test("Halves, quarters, thirds and maximize match a full grid of the same shape", arguments: scenarios)
    func snapMatchesGrid(scenario: SnapScenario) {
        let thirdsShape =
            scenario.orientation.longAxis == .horizontal
            ? GridShape(rows: 1, columns: 3) : GridShape(rows: 3, columns: 1)
        let cases: [(actions: [SnapAction], shape: GridShape)] = [
            ([.maximize], GridShape(rows: 1, columns: 1)),
            ([.leftHalf, .rightHalf], GridShape(rows: 1, columns: 2)),
            ([.topHalf, .bottomHalf], GridShape(rows: 2, columns: 1)),
            ([.topLeft, .topRight, .bottomLeft, .bottomRight], GridShape(rows: 2, columns: 2)),
            ([.firstThird, .centerThird, .lastThird], thirdsShape),
        ]
        for (actions, shape) in cases {
            #expect(snapFrames(actions, in: scenario) == gridFrames(shape, in: scenario), "\(actions) vs \(shape)")
        }
    }
}
