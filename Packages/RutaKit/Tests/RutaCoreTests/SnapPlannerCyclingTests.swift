import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Snap planner: cycling on repeated presses")
struct SnapPlannerCyclingTests {
    /// 16:9 with 8-point gaps: usable area (8, 8, 1904, 1064).
    let scenario = SnapScenario(display: SnapFixtures.landscape, gaps: SnapFixtures.eightPointGaps)

    static let cyclingActions: Set<SnapAction> = [
        .leftHalf, .rightHalf, .topHalf, .bottomHalf, .topLeft, .topRight, .bottomLeft, .bottomRight,
    ]

    @Test("Halves and quarters have three sizes; every other action has one", arguments: SnapAction.allCases)
    func variantCounts(action: SnapAction) {
        let expected = Self.cyclingActions.contains(action) ? 3 : 1
        #expect(scenario.planner.variantCount(for: action) == expected)
    }

    @Test("With cycling turned off, every action has one size", arguments: SnapAction.allCases)
    func variantCountsWithoutCycling(action: SnapAction) {
        let planner = SnapPlanner(gaps: scenario.gaps, options: SnapOptions(cycleOnRepeat: false))
        #expect(planner.variantCount(for: action) == 1)
    }

    /// Thirds of the width are 629.33 wide and of the height 349.33 tall; ⅔ is
    /// two of them plus the gap between.
    @Test(
        "Repeated presses go ½ → ⅔ → ⅓ along the axis the action splits",
        arguments: [
            (
                SnapAction.leftHalf,
                [
                    CGRect(x: 8, y: 8, width: 948, height: 1064),
                    CGRect(x: 8, y: 8, width: 1267, height: 1064),
                    CGRect(x: 8, y: 8, width: 629, height: 1064),
                ]
            ),
            (
                .rightHalf,
                [
                    CGRect(x: 964, y: 8, width: 948, height: 1064),
                    CGRect(x: 645, y: 8, width: 1267, height: 1064),
                    CGRect(x: 1283, y: 8, width: 629, height: 1064),
                ]
            ),
            (
                .topHalf,
                [
                    CGRect(x: 8, y: 8, width: 1904, height: 528),
                    CGRect(x: 8, y: 8, width: 1904, height: 707),
                    CGRect(x: 8, y: 8, width: 1904, height: 349),
                ]
            ),
            (
                .bottomHalf,
                [
                    CGRect(x: 8, y: 544, width: 1904, height: 528),
                    CGRect(x: 8, y: 365, width: 1904, height: 707),
                    CGRect(x: 8, y: 723, width: 1904, height: 349),
                ]
            ),
            (
                .topLeft,
                [
                    CGRect(x: 8, y: 8, width: 948, height: 528),
                    CGRect(x: 8, y: 8, width: 1267, height: 528),
                    CGRect(x: 8, y: 8, width: 629, height: 528),
                ]
            ),
            (
                .topRight,
                [
                    CGRect(x: 964, y: 8, width: 948, height: 528),
                    CGRect(x: 645, y: 8, width: 1267, height: 528),
                    CGRect(x: 1283, y: 8, width: 629, height: 528),
                ]
            ),
            (
                .bottomLeft,
                [
                    CGRect(x: 8, y: 544, width: 948, height: 528),
                    CGRect(x: 8, y: 544, width: 1267, height: 528),
                    CGRect(x: 8, y: 544, width: 629, height: 528),
                ]
            ),
            (
                .bottomRight,
                [
                    CGRect(x: 964, y: 544, width: 948, height: 528),
                    CGRect(x: 645, y: 544, width: 1267, height: 528),
                    CGRect(x: 1283, y: 544, width: 629, height: 528),
                ]
            ),
        ]
    )
    func cycle(action: SnapAction, expected: [CGRect]) {
        for (variant, frame) in expected.enumerated() {
            #expect(scenario.frame(action, variant: variant) == frame)
        }
    }

    @Test(
        "The variant wraps around in both directions",
        arguments: [(3, 0), (4, 1), (5, 2), (301, 1), (-1, 2), (-2, 1), (-3, 0)]
    )
    func wraps(variant: Int, equivalent: Int) {
        #expect(scenario.frame(.leftHalf, variant: variant) == scenario.frame(.leftHalf, variant: equivalent))
        #expect(scenario.frame(.bottomRight, variant: variant) == scenario.frame(.bottomRight, variant: equivalent))
    }

    @Test("With cycling turned off, every variant gives the action's own size", arguments: [0, 1, 2, -1])
    func noCyclingWhenOff(variant: Int) {
        var scenario = self.scenario
        scenario.options = SnapOptions(cycleOnRepeat: false)
        #expect(scenario.frame(.leftHalf, variant: variant) == CGRect(x: 8, y: 8, width: 948, height: 1064))
        #expect(scenario.frame(.topRight, variant: variant) == CGRect(x: 964, y: 8, width: 948, height: 528))
    }

    @Test(
        "Actions that don't cycle ignore the variant",
        arguments: SnapFixtures.singleDisplayActions.filter { !SnapPlannerCyclingTests.cyclingActions.contains($0) }
    )
    func nonCyclingIgnoresVariant(action: SnapAction) {
        #expect(scenario.frame(action, variant: 1) == scenario.frame(action, variant: 0))
        #expect(scenario.frame(action, variant: -1) == scenario.frame(action, variant: 0))
    }

    @Test("A cycled ⅔ and the opposite cycled ⅓ fill the axis together", arguments: SnapScenario.all)
    func cycledSizesTile(scenario: SnapScenario) throws {
        // Variant 1 is ⅔ and variant 2 is ⅓, so each pair should fill the axis.
        let pairs: [(lead: (SnapAction, Int), trail: (SnapAction, Int), axis: LayoutAxis)] = [
            ((.leftHalf, 1), (.rightHalf, 2), .horizontal),
            ((.leftHalf, 2), (.rightHalf, 1), .horizontal),
            ((.topHalf, 1), (.bottomHalf, 2), .vertical),
            ((.topHalf, 2), (.bottomHalf, 1), .vertical),
            ((.topLeft, 1), (.topRight, 2), .horizontal),
            ((.bottomLeft, 2), (.bottomRight, 1), .horizontal),
        ]
        for pair in pairs {
            let tiles = try [pair.lead, pair.trail].map { action, variant in
                try #require(scenario.frame(action, variant: variant)).segment(along: pair.axis)
            }
            SnapFixtures.expectTiles(tiles, cover: scenario.area.segment(along: pair.axis), gap: scenario.gaps.inner)
        }
    }

    @Test("On a landscape display, cycled halves land exactly on the thirds actions' frames")
    func cycledHalvesMatchThirds() {
        #expect(scenario.frame(.leftHalf, variant: 1) == scenario.frame(.firstTwoThirds))
        #expect(scenario.frame(.leftHalf, variant: 2) == scenario.frame(.firstThird))
        #expect(scenario.frame(.rightHalf, variant: 1) == scenario.frame(.lastTwoThirds))
        #expect(scenario.frame(.rightHalf, variant: 2) == scenario.frame(.lastThird))
    }

    @Test("On a portrait display, left and right halves still cycle their width")
    func portraitHalvesCycleWidth() {
        let portrait = SnapScenario(display: SnapFixtures.portrait, gaps: SnapFixtures.eightPointGaps)
        // Usable width 1064: thirds are (1064 - 16) / 3 = 349.33 wide.
        #expect(portrait.frame(.leftHalf, variant: 1) == CGRect(x: 8, y: 8, width: 707, height: 1904))
        #expect(portrait.frame(.rightHalf, variant: 2) == CGRect(x: 723, y: 8, width: 349, height: 1904))
    }
}
