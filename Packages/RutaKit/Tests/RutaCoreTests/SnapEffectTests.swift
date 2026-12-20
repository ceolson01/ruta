import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Snap effects: what a diagram of each action shows")
struct SnapEffectTests {
    /// Every action that puts a window in a fixed place, with the place in
    /// unit coordinates (y down), as the planner makes it.
    static let regions: [(SnapAction, CGRect)] = [
        (.leftHalf, CGRect(x: 0, y: 0, width: 0.5, height: 1)),
        (.rightHalf, CGRect(x: 0.5, y: 0, width: 0.5, height: 1)),
        (.topHalf, CGRect(x: 0, y: 0, width: 1, height: 0.5)),
        (.bottomHalf, CGRect(x: 0, y: 0.5, width: 1, height: 0.5)),
        (.topLeft, CGRect(x: 0, y: 0, width: 0.5, height: 0.5)),
        (.topRight, CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)),
        (.bottomLeft, CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)),
        (.bottomRight, CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)),
        (.firstThird, CGRect(x: 0, y: 0, width: 1.0 / 3, height: 1)),
        (.centerThird, CGRect(x: 1.0 / 3, y: 0, width: 1.0 / 3, height: 1)),
        (.lastThird, CGRect(x: 2.0 / 3, y: 0, width: 1.0 / 3, height: 1)),
        (.firstTwoThirds, CGRect(x: 0, y: 0, width: 2.0 / 3, height: 1)),
        (.lastTwoThirds, CGRect(x: 1.0 / 3, y: 0, width: 2.0 / 3, height: 1)),
        (.maximize, CGRect(x: 0, y: 0, width: 1, height: 1)),
    ]

    /// The actions with no fixed place, and what they're shown as instead.
    static let otherEffects: [(SnapAction, SnapEffect)] = [
        (.center, .centers),
        (.larger, .grows),
        (.smaller, .shrinks),
        (.nextDisplay, .movesToNextDisplay),
        (.previousDisplay, .movesToPreviousDisplay),
    ]

    @Test("Every action is described exactly once")
    func coversEveryAction() {
        let described = Self.regions.map(\.0) + Self.otherEffects.map(\.0)
        #expect(described.count == SnapAction.allCases.count)
        #expect(Set(described) == Set(SnapAction.allCases))
    }

    @Test("An action with a fixed place fills exactly that region", arguments: regions)
    func fixedRegion(action: SnapAction, expected: CGRect) {
        #expect(SnapEffect.unitRegion(of: action) == expected)
        #expect(action.effect == .fills(expected))
    }

    @Test("An action without a fixed place has no region", arguments: otherEffects)
    func noRegion(action: SnapAction, expected: SnapEffect) {
        #expect(SnapEffect.unitRegion(of: action) == nil)
        #expect(action.effect == expected)
    }

    @Test("Every region lies inside the unit square and isn't empty", arguments: SnapAction.allCases)
    func insideUnitSquare(action: SnapAction) {
        guard let region = SnapEffect.unitRegion(of: action) else { return }
        for value in [region.minX, region.minY, region.maxX, region.maxY] {
            #expect((0...1).contains(value))
        }
        #expect(region.width > 0)
        #expect(region.height > 0)
    }

    /// The region is what the planner does on a real landscape display
    /// without gaps: scaled to the display's usable area, each edge lands
    /// within half a point of the frame, the most the planner's rounding to
    /// whole points can move it.
    @Test(
        "A region matches the planner's frame on a real display",
        arguments: [SnapFixtures.landscape, SnapFixtures.laptop], regions.map(\.0))
    func matchesPlanner(display: Display, action: SnapAction) throws {
        let scenario = SnapScenario(display: display, gaps: .none)
        let region = try #require(SnapEffect.unitRegion(of: action))
        let frame = try #require(scenario.frame(action))
        let area = scenario.area
        let scaled = CGRect(
            x: area.minX + region.minX * area.width, y: area.minY + region.minY * area.height,
            width: region.width * area.width, height: region.height * area.height)
        #expect(abs(scaled.minX - frame.minX) <= 0.5)
        #expect(abs(scaled.maxX - frame.maxX) <= 0.5)
        #expect(abs(scaled.minY - frame.minY) <= 0.5)
        #expect(abs(scaled.maxY - frame.maxY) <= 0.5)
    }

    /// A fixed place means the window's own frame makes no difference. Each
    /// single-display action is planned for two very different windows: the
    /// frames agree exactly when the action has a region.
    @Test(
        "An action has a region exactly when its frame ignores the window", arguments: SnapFixtures.singleDisplayActions
    )
    func regionMeansWindowIndependent(action: SnapAction) {
        let scenario = SnapScenario(display: SnapFixtures.landscape, gaps: .none)
        let small = scenario.frame(action, window: CGRect(x: 40, y: 60, width: 300, height: 200))
        let large = scenario.frame(action, window: CGRect(x: 500, y: 300, width: 1200, height: 700))
        #expect((small == large) == (SnapEffect.unitRegion(of: action) != nil))
    }

    /// Halves, quarters and thirds are each a family that shares the screen
    /// out: side by side, they cover it with no overlap.
    @Test(
        "Each family of regions covers the screen exactly once",
        arguments: [
            [SnapAction.leftHalf, .rightHalf],
            [.topHalf, .bottomHalf],
            [.topLeft, .topRight, .bottomLeft, .bottomRight],
            [.firstThird, .centerThird, .lastThird],
            [.firstTwoThirds, .lastThird],
            [.firstThird, .lastTwoThirds],
        ])
    func familiesTile(actions: [SnapAction]) throws {
        let regions = try actions.map { try #require(SnapEffect.unitRegion(of: $0)) }
        let totalArea = regions.reduce(0) { $0 + $1.width * $1.height }
        #expect(abs(totalArea - 1) < 1e-9)
        for (index, region) in regions.enumerated() {
            for other in regions[(index + 1)...] {
                let overlap = region.intersection(other)
                #expect(overlap.isNull || overlap.width * overlap.height < 1e-9)
            }
        }
    }
}
