import CoreGraphics
import Testing

@testable import RutaCore

/// Invariants that must hold for every window count, display, strategy and
/// gap, for every shape a repeat press can cycle to.
@Suite("Grid properties")
struct GridPropertyTests {
    /// The areas the grid is checked in: landscape, portrait and square.
    /// Several sit away from the origin, as secondary displays do, including
    /// at negative coordinates.
    static let areas: [CGRect] = [
        CGRect(x: 0, y: 25, width: 1920, height: 1080),
        CGRect(x: 0, y: 0, width: 1512, height: 982),
        CGRect(x: -3440, y: -200, width: 3440, height: 1440),
        CGRect(x: 1512, y: -1920, width: 1080, height: 1920),
        CGRect(x: 0, y: 0, width: 3360, height: 1890),
        CGRect(x: 3360, y: -400, width: 1440, height: 2560),
        CGRect(x: -2560, y: 0, width: 2560, height: 2880),
        CGRect(x: 0, y: 1890, width: 1600, height: 1600),
    ]

    /// Every area is checked on a display facing either way. The orientation
    /// comes from the display, not the area, so they can disagree: a square
    /// display with the Dock down one side has an area taller than wide.
    static let orientations: [DisplayOrientation] = [.landscape, .portrait]

    /// One combination of strategy and gap, run against every area and count.
    struct Setup: Sendable, CustomTestStringConvertible {
        let strategy: UnevenStrategy
        let gap: CGFloat

        var testDescription: String { "\(strategy.rawValue), gap \(Int(gap))" }

        static let all = UnevenStrategy.allCases.flatMap { strategy in
            [0, 8].map { Setup(strategy: strategy, gap: $0) }
        }
    }

    @Test("Every plan places each window exactly once, inside the area, without overlaps", arguments: Setup.all, areas)
    func invariants(setup: Setup, area: CGRect) {
        let options = GridOptions(unevenStrategy: setup.strategy)
        let planner = GridPlanner(options: options, innerGap: setup.gap)
        for orientation in Self.orientations {
            for count in 1...16 {
                let windows = GridFixtures.cascadedWindows(count)
                let best = planner.plan(windows: windows, in: area, orientation: orientation, variant: 0, appOrder: [])
                for variant in 0..<best.variantCount {
                    let plan = planner.plan(
                        windows: windows, in: area, orientation: orientation, variant: variant, appOrder: [])
                    check(plan, windows: windows, area: area, orientation: orientation, setup: setup, options: options)
                }
            }
        }
    }

    @Test(
        "Under focused larger with leftover cells, slot 0 is the largest frame, for every shape the planner ranks",
        arguments: [0, 8] as [CGFloat], areas)
    func focusedSlotIsLargest(gap: CGFloat, area: CGRect) {
        // The widest limits allowed, so the planner ranks as many shapes as it can.
        let planner = GridPlanner(options: GridOptions(maxColumns: 8, maxRows: 6), innerGap: gap)
        for orientation in Self.orientations {
            for count in 1...60 {
                let ranked = planner.rankedShapes(count: count, in: area.size, orientation: orientation)
                for shape in ranked where shape.capacity > count {
                    let frames = planner.slotFrames(shape: shape, count: count, in: area)
                    let focused = frames[0].width * frames[0].height
                    #expect(
                        frames.dropFirst().allSatisfy { $0.width * $0.height < focused },
                        "\(count) windows in \(shape), gap \(gap), \(area), \(orientation)")
                }
            }
        }
    }

    private func check(
        _ plan: TilePlan, windows: [WindowSnapshot], area: CGRect, orientation: DisplayOrientation, setup: Setup,
        options: GridOptions
    ) {
        let context: Comment =
            "\(windows.count) windows, \(plan.shape), \(setup.testDescription), \(area), \(orientation)"
        let frames = plan.layout.placements.map(\.frame)

        #expect(frames.count == windows.count, context)
        #expect(Set(plan.layout.windowIDs) == Set(windows.map(\.id)), context)
        #expect(frames.allSatisfy { area.contains($0) }, context)
        #expect(frames.allSatisfy(GridFixtures.hasWholePointEdges), context)
        #expect(frames.allSatisfy { $0.width > 0 && $0.height > 0 }, context)
        #expect(GridFixtures.areSeparated(frames, by: setup.gap), context)

        // The limits are named for landscape; a portrait display swaps them,
        // whatever the area's shape.
        let isPortrait = orientation == .portrait
        let columnLimit = isPortrait ? options.maxRows : options.maxColumns
        let rowLimit = isPortrait ? options.maxColumns : options.maxRows
        let isRelaxed = windows.count > rowLimit * columnLimit
        if isRelaxed {
            #expect(plan.shape.columns == columnLimit, context)
        } else {
            #expect(plan.shape.rows <= rowLimit && plan.shape.columns <= columnLimit, context)
        }

        // Without gaps, strategies that leave no cell empty cover the area exactly.
        if setup.gap == 0 && setup.strategy != .uniform {
            #expect(GridFixtures.totalArea(frames) == area.width * area.height, context)
        }
    }
}
