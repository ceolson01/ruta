import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Snap planner: on a given display")
struct SnapPlannerOnDisplayTests {
    static let left = Display(
        id: DisplayID(rawValue: 1), name: "Left",
        frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 0, y: 25, width: 1920, height: 1055),
        isPrimary: true)
    static let right = Display(
        id: DisplayID(rawValue: 2), name: "Right",
        frame: CGRect(x: 1920, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 1920, y: 0, width: 1440, height: 900),
        isPrimary: false)

    let planner = SnapPlanner(gaps: SnapFixtures.eightPointGaps, options: SnapOptions())
    let layout = ScreenLayout(displays: [Self.left, Self.right])

    @Test(
        "For a window on the display, it plans what the planner plans",
        arguments: [SnapAction.leftHalf, .rightHalf, .topLeft, .bottomRight, .maximize, .firstThird])
    func sameAsPlanner(action: SnapAction) {
        let window = CGRect(x: 100, y: 100, width: 800, height: 600)
        #expect(
            planner.frame(for: action, variant: 0, window: window, on: Self.left)
                == planner.frame(for: action, variant: 0, window: window, layout: layout))
    }

    @Test("It snaps on the display given, though the window overlaps another more")
    func givenDisplayWins() throws {
        // Mostly over the left display, but dropped on the right one.
        let window = CGRect(x: 1500, y: 100, width: 800, height: 600)
        let frame = try #require(planner.frame(for: .rightHalf, variant: 0, window: window, on: Self.right))
        let area = Self.right.usableFrame(gaps: SnapFixtures.eightPointGaps)
        #expect(area.contains(frame))
        #expect(frame.maxX == area.maxX)
        #expect(planner.frame(for: .rightHalf, variant: 0, window: window, layout: layout) != frame)
    }

    @Test("Moving to another display doesn't apply: there's only the one")
    func noOtherDisplay() {
        let window = CGRect(x: 100, y: 100, width: 800, height: 600)
        #expect(planner.frame(for: .nextDisplay, variant: 0, window: window, on: Self.left) == nil)
        #expect(planner.frame(for: .previousDisplay, variant: 0, window: window, on: Self.left) == nil)
    }
}
