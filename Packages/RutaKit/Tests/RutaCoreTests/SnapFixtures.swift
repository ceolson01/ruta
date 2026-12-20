import CoreGraphics
import Testing

@testable import RutaCore

/// Displays and gap settings shared by the snap planner tests.
enum SnapFixtures {
    /// A 16:9 external display whose visible frame is the whole display.
    static let landscape = Display(
        id: DisplayID(rawValue: 1), name: "16:9",
        frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
        isPrimary: true)

    /// A 14" MacBook Pro (16:10): the menu bar, as tall as the camera notch,
    /// takes 33 points off the top of the visible frame.
    static let laptop = Display(
        id: DisplayID(rawValue: 2), name: "16:10",
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 949),
        isPrimary: true)

    /// A 1080p display turned on its side.
    static let portrait = Display(
        id: DisplayID(rawValue: 3), name: "portrait",
        frame: CGRect(x: 0, y: 0, width: 1080, height: 1920),
        visibleFrame: CGRect(x: 0, y: 0, width: 1080, height: 1920),
        isPrimary: true)

    /// 8 points between windows and along every screen edge. Ruta's defaults
    /// are no gaps; these make sure the gap math is checked too.
    static let eightPointGaps = GapOptions(inner: 8, screenEdge: EdgeInsets(all: 8))

    /// Every action except the two that move a window to another display,
    /// which need more than one display.
    static let singleDisplayActions = SnapAction.allCases.filter { action in
        action != .nextDisplay && action != .previousDisplay
    }
}

/// One display and gap setting for a snap test to run against.
struct SnapScenario: Sendable, CustomTestStringConvertible {
    let display: Display
    let gaps: GapOptions
    var options = SnapOptions()

    /// Every combination of the three test displays with no gaps and 8-point gaps.
    static let all: [SnapScenario] = [SnapFixtures.landscape, SnapFixtures.laptop, SnapFixtures.portrait]
        .flatMap { display in
            [
                SnapScenario(display: display, gaps: .none),
                SnapScenario(display: display, gaps: SnapFixtures.eightPointGaps),
            ]
        }

    var testDescription: String { "\(display.name), \(Int(gaps.inner))-point gaps" }

    var planner: SnapPlanner { SnapPlanner(gaps: gaps, options: options) }
    var layout: ScreenLayout { ScreenLayout(displays: [display]) }
    var area: CGRect { display.usableFrame(gaps: gaps) }
    var orientation: DisplayOrientation { DisplayOrientation(of: display) }

    /// A window floating in the area. Its edges are deliberately not on whole
    /// points, so actions that keep its size have to round.
    var floatingWindow: CGRect {
        CGRect(x: area.minX + 101.3, y: area.minY + 77.7, width: 640.4, height: 480.6)
    }

    /// The planner's frame for `action`, for `window` or else the floating window.
    func frame(_ action: SnapAction, variant: Int = 0, window: CGRect? = nil) -> CGRect? {
        planner.frame(for: action, variant: variant, window: window ?? floatingWindow, layout: layout)
    }
}

// Helpers live in the `SnapFixtures` namespace rather than as free functions or
// `CGRect` extensions, so they can't collide with other suites' helpers.
extension SnapFixtures {
    /// Expects `tiles`, in order, to cover `area` exactly: the first starts at
    /// the area's lower end, each one starts `gap` points after the one before
    /// it ends, and the last ends at the area's upper end.
    static func expectTiles(
        _ tiles: [AxisSegment], cover area: AxisSegment, gap: CGFloat,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        guard let first = tiles.first, let last = tiles.last else {
            Issue.record("No tiles", sourceLocation: sourceLocation)
            return
        }
        #expect(first.lower == area.lower, sourceLocation: sourceLocation)
        for (before, after) in zip(tiles, tiles.dropFirst()) {
            #expect(after.lower - before.upper == gap, sourceLocation: sourceLocation)
        }
        #expect(last.upper == area.upper, sourceLocation: sourceLocation)
    }

    /// Whether all four edges of `rect` are on whole points.
    static func isOnWholePoints(_ rect: CGRect) -> Bool {
        [rect.minX, rect.maxX, rect.minY, rect.maxY].allSatisfy { $0 == $0.rounded() }
    }
}
