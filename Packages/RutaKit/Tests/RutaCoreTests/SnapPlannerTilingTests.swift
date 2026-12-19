import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Snap planner: tiling actions")
struct SnapPlannerTilingTests {
    // MARK: Exact frames

    /// Usable area (8, 8, 1904, 1064). Halves are (1904 - 8) / 2 = 948 wide;
    /// thirds are (1904 - 16) / 3 = 629.33 wide, so their edges round.
    @Test(
        "16:9 display with 8-point gaps",
        arguments: [
            (SnapAction.leftHalf, CGRect(x: 8, y: 8, width: 948, height: 1064)),
            (.rightHalf, CGRect(x: 964, y: 8, width: 948, height: 1064)),
            (.topHalf, CGRect(x: 8, y: 8, width: 1904, height: 528)),
            (.bottomHalf, CGRect(x: 8, y: 544, width: 1904, height: 528)),
            (.topLeft, CGRect(x: 8, y: 8, width: 948, height: 528)),
            (.topRight, CGRect(x: 964, y: 8, width: 948, height: 528)),
            (.bottomLeft, CGRect(x: 8, y: 544, width: 948, height: 528)),
            (.bottomRight, CGRect(x: 964, y: 544, width: 948, height: 528)),
            (.firstThird, CGRect(x: 8, y: 8, width: 629, height: 1064)),
            (.centerThird, CGRect(x: 645, y: 8, width: 630, height: 1064)),
            (.lastThird, CGRect(x: 1283, y: 8, width: 629, height: 1064)),
            (.firstTwoThirds, CGRect(x: 8, y: 8, width: 1267, height: 1064)),
            (.lastTwoThirds, CGRect(x: 645, y: 8, width: 1267, height: 1064)),
            (.maximize, CGRect(x: 8, y: 8, width: 1904, height: 1064)),
        ]
    )
    func landscapeWithGaps(action: SnapAction, expected: CGRect) {
        let scenario = SnapScenario(display: SnapFixtures.landscape, gaps: SnapFixtures.eightPointGaps)
        #expect(scenario.frame(action) == expected)
    }

    /// Usable area (0, 33, 1512, 949): the menu bar takes the top 33 points.
    /// Halves of 949 are 474.5 tall, so the top half rounds down to 475 and
    /// the bottom half starts where it ends.
    @Test(
        "16:10 laptop with a menu bar and no gaps",
        arguments: [
            (SnapAction.leftHalf, CGRect(x: 0, y: 33, width: 756, height: 949)),
            (.rightHalf, CGRect(x: 756, y: 33, width: 756, height: 949)),
            (.topHalf, CGRect(x: 0, y: 33, width: 1512, height: 475)),
            (.bottomHalf, CGRect(x: 0, y: 508, width: 1512, height: 474)),
            (.topLeft, CGRect(x: 0, y: 33, width: 756, height: 475)),
            (.topRight, CGRect(x: 756, y: 33, width: 756, height: 475)),
            (.bottomLeft, CGRect(x: 0, y: 508, width: 756, height: 474)),
            (.bottomRight, CGRect(x: 756, y: 508, width: 756, height: 474)),
            (.firstThird, CGRect(x: 0, y: 33, width: 504, height: 949)),
            (.centerThird, CGRect(x: 504, y: 33, width: 504, height: 949)),
            (.lastThird, CGRect(x: 1008, y: 33, width: 504, height: 949)),
            (.firstTwoThirds, CGRect(x: 0, y: 33, width: 1008, height: 949)),
            (.lastTwoThirds, CGRect(x: 504, y: 33, width: 1008, height: 949)),
            (.maximize, CGRect(x: 0, y: 33, width: 1512, height: 949)),
        ]
    )
    func laptopWithoutGaps(action: SnapAction, expected: CGRect) {
        let scenario = SnapScenario(display: SnapFixtures.laptop, gaps: .none)
        #expect(scenario.frame(action) == expected)
    }

    /// Usable area (8, 8, 1064, 1904). Halves still split left/right and
    /// top/bottom, but thirds become rows, first at the top.
    @Test(
        "Portrait display with 8-point gaps",
        arguments: [
            (SnapAction.leftHalf, CGRect(x: 8, y: 8, width: 528, height: 1904)),
            (.rightHalf, CGRect(x: 544, y: 8, width: 528, height: 1904)),
            (.topHalf, CGRect(x: 8, y: 8, width: 1064, height: 948)),
            (.bottomHalf, CGRect(x: 8, y: 964, width: 1064, height: 948)),
            (.topLeft, CGRect(x: 8, y: 8, width: 528, height: 948)),
            (.topRight, CGRect(x: 544, y: 8, width: 528, height: 948)),
            (.bottomLeft, CGRect(x: 8, y: 964, width: 528, height: 948)),
            (.bottomRight, CGRect(x: 544, y: 964, width: 528, height: 948)),
            (.firstThird, CGRect(x: 8, y: 8, width: 1064, height: 629)),
            (.centerThird, CGRect(x: 8, y: 645, width: 1064, height: 630)),
            (.lastThird, CGRect(x: 8, y: 1283, width: 1064, height: 629)),
            (.firstTwoThirds, CGRect(x: 8, y: 8, width: 1064, height: 1267)),
            (.lastTwoThirds, CGRect(x: 8, y: 645, width: 1064, height: 1267)),
            (.maximize, CGRect(x: 8, y: 8, width: 1064, height: 1904)),
        ]
    )
    func portraitWithGaps(action: SnapAction, expected: CGRect) {
        let scenario = SnapScenario(display: SnapFixtures.portrait, gaps: SnapFixtures.eightPointGaps)
        #expect(scenario.frame(action) == expected)
    }

    // MARK: Tiles fit together

    @Test("Left and right halves fill the width with one gap between them", arguments: SnapScenario.all)
    func horizontalHalvesTile(scenario: SnapScenario) throws {
        let left = try #require(scenario.frame(.leftHalf))
        let right = try #require(scenario.frame(.rightHalf))
        SnapFixtures.expectTiles(
            [left.horizontalSegment, right.horizontalSegment], cover: scenario.area.horizontalSegment,
            gap: scenario.gaps.inner)
        #expect(left.verticalSegment == scenario.area.verticalSegment)
        #expect(right.verticalSegment == scenario.area.verticalSegment)
    }

    @Test("Top and bottom halves fill the height with one gap between them", arguments: SnapScenario.all)
    func verticalHalvesTile(scenario: SnapScenario) throws {
        let top = try #require(scenario.frame(.topHalf))
        let bottom = try #require(scenario.frame(.bottomHalf))
        SnapFixtures.expectTiles(
            [top.verticalSegment, bottom.verticalSegment], cover: scenario.area.verticalSegment,
            gap: scenario.gaps.inner)
        #expect(top.horizontalSegment == scenario.area.horizontalSegment)
        #expect(bottom.horizontalSegment == scenario.area.horizontalSegment)
    }

    @Test("The four quarters form a 2×2 grid over the area", arguments: SnapScenario.all)
    func quartersTile(scenario: SnapScenario) throws {
        let topLeft = try #require(scenario.frame(.topLeft))
        let topRight = try #require(scenario.frame(.topRight))
        let bottomLeft = try #require(scenario.frame(.bottomLeft))
        let bottomRight = try #require(scenario.frame(.bottomRight))
        let area = scenario.area
        let gap = scenario.gaps.inner
        for row in [[topLeft, topRight], [bottomLeft, bottomRight]] {
            SnapFixtures.expectTiles(row.map(\.horizontalSegment), cover: area.horizontalSegment, gap: gap)
        }
        for column in [[topLeft, bottomLeft], [topRight, bottomRight]] {
            SnapFixtures.expectTiles(column.map(\.verticalSegment), cover: area.verticalSegment, gap: gap)
        }
    }

    @Test("The three thirds run along the long axis and fill it", arguments: SnapScenario.all)
    func thirdsTile(scenario: SnapScenario) throws {
        let thirds = try [SnapAction.firstThird, .centerThird, .lastThird].map { try #require(scenario.frame($0)) }
        let long = scenario.orientation.longAxis
        SnapFixtures.expectTiles(
            thirds.map { $0.segment(along: long) }, cover: scenario.area.segment(along: long), gap: scenario.gaps.inner)
        for third in thirds {
            #expect(third.segment(along: long.other) == scenario.area.segment(along: long.other))
        }
    }

    @Test("Two-thirds and the opposite third fill the long axis together", arguments: SnapScenario.all)
    func twoThirdsTile(scenario: SnapScenario) throws {
        let long = scenario.orientation.longAxis
        let area = scenario.area.segment(along: long)
        for pair in [[SnapAction.firstTwoThirds, .lastThird], [.firstThird, .lastTwoThirds]] {
            let tiles = try pair.map { try #require(scenario.frame($0)).segment(along: long) }
            SnapFixtures.expectTiles(tiles, cover: area, gap: scenario.gaps.inner)
        }
    }

    // MARK: Invariants

    @Test(
        "Every action lands on whole points, inside the usable area",
        arguments: SnapFixtures.singleDisplayActions, SnapScenario.all
    )
    func wholePointsInsideArea(action: SnapAction, scenario: SnapScenario) throws {
        let frame = try #require(scenario.frame(action))
        #expect(SnapFixtures.isOnWholePoints(frame))
        #expect(scenario.area.contains(frame))
        #expect(!frame.isEmpty)
    }

    @Test("Tiling ignores where the window was, apart from which display it's on")
    func tilingIgnoresWindowFrame() {
        let scenario = SnapScenario(display: SnapFixtures.landscape, gaps: SnapFixtures.eightPointGaps)
        let windows = [
            CGRect(x: 0, y: 0, width: 100, height: 100),
            CGRect(x: 1500, y: 900, width: 1000, height: 700),
            CGRect(x: -50, y: -50, width: 3000, height: 2000),
        ]
        for window in windows {
            #expect(scenario.frame(.leftHalf, window: window) == CGRect(x: 8, y: 8, width: 948, height: 1064))
        }
    }

    // MARK: Which display

    @Test("The window snaps on the display it overlaps most")
    func snapsOnWindowsDisplay() {
        let left = Display(
            id: DisplayID(rawValue: 10), name: "Left",
            frame: CGRect(x: 0, y: 0, width: 1000, height: 1000),
            visibleFrame: CGRect(x: 0, y: 0, width: 1000, height: 1000),
            isPrimary: true)
        let right = Display(
            id: DisplayID(rawValue: 11), name: "Right",
            frame: CGRect(x: 1000, y: 0, width: 500, height: 1000),
            visibleFrame: CGRect(x: 1000, y: 0, width: 500, height: 1000),
            isPrimary: false)
        let planner = SnapPlanner(gaps: .none, options: SnapOptions())
        // 100 points on the left display, 300 on the right one.
        let window = CGRect(x: 900, y: 100, width: 400, height: 300)
        let frame = planner.frame(
            for: .leftHalf, variant: 0, window: window, layout: ScreenLayout(displays: [left, right]))
        #expect(frame == CGRect(x: 1000, y: 0, width: 250, height: 1000))
    }

    @Test("With no displays there is no frame")
    func noDisplays() {
        let planner = SnapPlanner(gaps: .none, options: SnapOptions())
        let window = CGRect(x: 0, y: 0, width: 100, height: 100)
        #expect(planner.frame(for: .maximize, variant: 0, window: window, layout: ScreenLayout(displays: [])) == nil)
    }

    @Test("Screen-edge gaps that leave no usable area give no frame", arguments: SnapAction.allCases)
    func noUsableArea(action: SnapAction) {
        // The largest allowed screen-edge gaps, 200 points on each side,
        // leave nothing of a 400-point-wide display.
        let small = Display(
            id: DisplayID(rawValue: 12), name: "Small",
            frame: CGRect(x: 0, y: 0, width: 400, height: 600),
            visibleFrame: CGRect(x: 0, y: 0, width: 400, height: 600),
            isPrimary: true)
        let planner = SnapPlanner(gaps: GapOptions(inner: 8, screenEdge: EdgeInsets(all: 200)), options: SnapOptions())
        let window = CGRect(x: 100, y: 100, width: 200, height: 300)
        #expect(planner.frame(for: action, variant: 0, window: window, layout: ScreenLayout(displays: [small])) == nil)
    }

    @Test("Screen-edge gaps beyond the limit are clamped to it, not taken at face value")
    func oversizedEdgeGapsClamped() {
        // 600-point gaps would leave a 1920×1080 display nothing; clamped to
        // 200, they leave the middle 1520×680.
        let planner = SnapPlanner(gaps: GapOptions(inner: 8, screenEdge: EdgeInsets(all: 600)), options: SnapOptions())
        let layout = ScreenLayout(displays: [SnapFixtures.landscape])
        let window = CGRect(x: 100, y: 100, width: 800, height: 600)
        #expect(
            planner.frame(for: .maximize, variant: 0, window: window, layout: layout)
                == CGRect(x: 200, y: 200, width: 1520, height: 680))
    }
}
