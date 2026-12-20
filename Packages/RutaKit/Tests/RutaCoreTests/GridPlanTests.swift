import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Grid plan")
struct GridPlanTests {
    typealias Fixtures = GridFixtures
    let area = GridFixtures.largeDisplay.area
    let orientation = GridFixtures.largeDisplay.orientation

    @Test("No windows gives an empty plan with nothing to cycle")
    func emptyPlan() {
        let plan = Fixtures.defaultPlanner().plan(
            windows: [], in: area, orientation: orientation, variant: 2, appOrder: [])
        #expect(
            plan == TilePlan(layout: LayoutPlan(), shape: GridShape(rows: 1, columns: 1), variant: 0, variantCount: 0))
    }

    @Test("One window fills the whole area")
    func singleWindow() {
        let window = Fixtures.window(1, focused: true)
        let plan = Fixtures.defaultPlanner().plan(
            windows: [window], in: area, orientation: orientation, variant: 0, appOrder: [])
        #expect(plan.layout == LayoutPlan([Placement(windowID: window.id, frame: area)]))
        #expect(plan.shape == GridShape(rows: 1, columns: 1))
        #expect(plan.variantCount == 1)
    }

    @Test("Cycling offers the best three shapes, best first")
    func variants() {
        let planner = Fixtures.defaultPlanner()
        let windows = Fixtures.cascadedWindows(6)
        let shapes = (0..<3).map {
            planner.plan(windows: windows, in: area, orientation: orientation, variant: $0, appOrder: []).shape
        }
        #expect(shapes == Array(planner.rankedShapes(count: 6, in: area.size, orientation: orientation).prefix(3)))
        #expect(shapes.first == GridShape(rows: 2, columns: 3))
        #expect(
            planner.plan(windows: windows, in: area, orientation: orientation, variant: 0, appOrder: []).variantCount
                == 3)
    }

    @Test("Cycling stops at three shapes even when more would fit")
    func cycleLimit() {
        let planner = Fixtures.defaultPlanner {
            $0.maxColumns = 6
            $0.maxRows = 6
        }
        // Six windows could now go in any of six shapes, 6×1 through 1×6.
        #expect(planner.rankedShapes(count: 6, in: area.size, orientation: orientation).count == 6)
        let plan = planner.plan(
            windows: Fixtures.cascadedWindows(6), in: area, orientation: orientation, variant: 0, appOrder: [])
        #expect(plan.variantCount == GridPlanner.cycleVariantLimit)
    }

    @Test(
        "The variant wraps around in both directions",
        arguments: [(0, 0), (1, 1), (2, 2), (3, 0), (4, 1), (-1, 2), (-3, 0), (Int.min, 1), (Int.max, 1)])
    func variantWraps(requested: Int, used: Int) {
        let planner = Fixtures.defaultPlanner()
        let windows = Fixtures.cascadedWindows(6)
        let plan = planner.plan(windows: windows, in: area, orientation: orientation, variant: requested, appOrder: [])
        #expect(plan.variant == used)
        #expect(plan.shape == planner.rankedShapes(count: 6, in: area.size, orientation: orientation)[used])
    }

    @Test("Fewer candidates than the cycle limit means fewer variants")
    func fewerVariants() {
        let planner = Fixtures.defaultPlanner()
        // Two windows can only go side by side or stacked.
        #expect(
            planner.plan(
                windows: Fixtures.cascadedWindows(2), in: area, orientation: orientation, variant: 0, appOrder: []
            ).variantCount == 2)
        // Past the limits there is a single relaxed shape.
        #expect(
            planner.plan(
                windows: Fixtures.cascadedWindows(13), in: area, orientation: orientation, variant: 0, appOrder: []
            ).variantCount == 1)
    }

    @Test("With cycling off there is one variant, whatever is asked for")
    func cyclingOff() {
        let planner = Fixtures.defaultPlanner { $0.cycleOnRepeat = false }
        let plan = planner.plan(
            windows: Fixtures.cascadedWindows(6), in: area, orientation: orientation, variant: 2, appOrder: [])
        #expect(plan.variantCount == 1)
        #expect(plan.variant == 0)
        #expect(plan.shape == GridShape(rows: 2, columns: 3))
    }

    @Test("Windows fill the slots in order, and the focused window gets the large slot")
    func placementsFollowSlots() {
        let planner = Fixtures.defaultPlanner()
        var windows = Fixtures.cascadedWindows(5)
        // Make the last window the focused one.
        windows = windows.map { Fixtures.window($0.id.rawValue, at: $0.frame, focused: $0.id.rawValue == 5) }
        let plan = planner.plan(windows: windows, in: area, orientation: orientation, variant: 0, appOrder: [])
        let frames = planner.slotFrames(shape: plan.shape, count: 5, in: area)
        #expect(plan.layout.placements.map(\.frame) == frames)
        #expect(plan.layout.windowIDs.map(\.rawValue) == [5, 1, 2, 3, 4])
        #expect(plan.layout.frame(for: WindowID(rawValue: 5))?.height == area.height)
    }

    @Test("App order decides which app's windows come first")
    func appOrderInPlan() {
        let windows = [
            Fixtures.window(1, Fixtures.chrome, at: CGRect(x: 0, y: 0, width: 500, height: 500), focused: true),
            Fixtures.window(2, Fixtures.terminal, at: CGRect(x: 600, y: 0, width: 500, height: 500)),
            Fixtures.window(3, Fixtures.notes, at: CGRect(x: 1200, y: 0, width: 500, height: 500)),
            Fixtures.window(4, Fixtures.terminal, at: CGRect(x: 1800, y: 0, width: 500, height: 500)),
        ]
        let plan = Fixtures.defaultPlanner().plan(
            windows: windows, in: area, orientation: orientation, variant: 0,
            appOrder: ["com.apple.Notes", "com.apple.Terminal"])
        #expect(plan.layout.windowIDs.map(\.rawValue) == [1, 3, 2, 4])
    }

    @Test(
        "Tiling windows that are already tiled changes nothing",
        arguments: UnevenStrategy.allCases, WindowOrderingPolicy.allCases)
    func idempotent(strategy: UnevenStrategy, policy: WindowOrderingPolicy) {
        let planner = Fixtures.defaultPlanner {
            $0.unevenStrategy = strategy
            $0.ordering = policy
        }
        for count in 1...12 {
            let first = planner.plan(
                windows: Fixtures.cascadedWindows(count), in: area, orientation: orientation, variant: 0, appOrder: [])
            let tiled = first.layout.placements.map { placement in
                Fixtures.window(
                    placement.windowID.rawValue, at: placement.frame, focused: placement.windowID.rawValue == 1)
            }
            let second = planner.plan(windows: tiled, in: area, orientation: orientation, variant: 0, appOrder: [])
            #expect(second == first, "\(count) windows, \(strategy), \(policy)")
        }
    }
}
