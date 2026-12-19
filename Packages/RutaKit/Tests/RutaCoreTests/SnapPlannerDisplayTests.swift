import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Snap planner: next and previous display")
struct SnapPlannerDisplayTests {
    // MARK: Three displays with round numbers

    /// Left of and above the primary display, so its coordinates are negative.
    static let left = Display(
        id: DisplayID(rawValue: 20), name: "Left",
        frame: CGRect(x: -2000, y: -500, width: 2000, height: 1000),
        visibleFrame: CGRect(x: -2000, y: -500, width: 2000, height: 1000),
        isPrimary: false)
    static let middle = Display(
        id: DisplayID(rawValue: 21), name: "Middle",
        frame: CGRect(x: 0, y: 0, width: 1000, height: 1000),
        visibleFrame: CGRect(x: 0, y: 0, width: 1000, height: 1000),
        isPrimary: true)
    static let right = Display(
        id: DisplayID(rawValue: 22), name: "Right",
        frame: CGRect(x: 1000, y: 0, width: 500, height: 1000),
        visibleFrame: CGRect(x: 1000, y: 0, width: 500, height: 1000),
        isPrimary: false)

    let threeDisplays = ScreenLayout(displays: [Self.middle, Self.right, Self.left])
    let planner = SnapPlanner(gaps: .none, options: SnapOptions())

    /// A quarter of the way across the middle display and a tenth of the way
    /// down, half its width and four tenths of its height.
    let window = CGRect(x: 250, y: 100, width: 500, height: 400)

    func move(_ window: CGRect, _ action: SnapAction, in layout: ScreenLayout) -> CGRect? {
        planner.frame(for: action, variant: 0, window: window, layout: layout)
    }

    @Test("Next display keeps the window's relative position and size")
    func nextKeepsRelativeFrame() {
        #expect(move(window, .nextDisplay, in: threeDisplays) == CGRect(x: 1125, y: 100, width: 250, height: 400))
    }

    @Test("Previous display keeps the window's relative position and size, at negative coordinates")
    func previousKeepsRelativeFrame() {
        #expect(
            move(window, .previousDisplay, in: threeDisplays) == CGRect(x: -1500, y: -400, width: 1000, height: 400))
    }

    @Test("Next display goes left to right and wraps around to the first display")
    func nextCyclesThroughDisplays() throws {
        let onRight = try #require(move(window, .nextDisplay, in: threeDisplays))
        let onLeft = try #require(move(onRight, .nextDisplay, in: threeDisplays))
        let backOnMiddle = try #require(move(onLeft, .nextDisplay, in: threeDisplays))
        #expect(threeDisplays.display(for: onRight)?.id == Self.right.id)
        #expect(threeDisplays.display(for: onLeft)?.id == Self.left.id)
        #expect(backOnMiddle == window)
    }

    @Test("Previous display goes right to left and wraps around to the last display")
    func previousCyclesThroughDisplays() throws {
        let onLeft = try #require(move(window, .previousDisplay, in: threeDisplays))
        let onRight = try #require(move(onLeft, .previousDisplay, in: threeDisplays))
        let backOnMiddle = try #require(move(onRight, .previousDisplay, in: threeDisplays))
        #expect(threeDisplays.display(for: onLeft)?.id == Self.left.id)
        #expect(threeDisplays.display(for: onRight)?.id == Self.right.id)
        #expect(backOnMiddle == window)
    }

    @Test("A window that would stick out of the new display is moved back onto it")
    func clampsToDestination() {
        // Proportionally it would land at (-600, 300, 800, 300), past the left
        // display's right and bottom edges.
        let nearCorner = CGRect(x: 700, y: 800, width: 400, height: 300)
        #expect(
            move(nearCorner, .previousDisplay, in: threeDisplays) == CGRect(x: -800, y: 200, width: 800, height: 300))
    }

    @Test("Moved frames land on whole points inside the destination's usable area")
    func roundsInsideDestination() throws {
        // Maps to fractional coordinates on both neighbors.
        let window = CGRect(x: 123, y: 457, width: 333, height: 271)
        for action in [SnapAction.nextDisplay, .previousDisplay] {
            let frame = try #require(move(window, action, in: threeDisplays))
            let destination = try #require(threeDisplays.display(for: frame))
            #expect(SnapFixtures.isOnWholePoints(frame))
            #expect(destination.visibleFrame.contains(frame))
        }
    }

    // MARK: A laptop with an external display

    /// The 14" MacBook Pro, with a 1080p display to its left, bottoms aligned.
    static let external = Display(
        id: DisplayID(rawValue: 30), name: "External",
        frame: CGRect(x: -1920, y: -98, width: 1920, height: 1080),
        visibleFrame: CGRect(x: -1920, y: -98, width: 1920, height: 1080),
        isPrimary: false)

    let twoDisplays = ScreenLayout(displays: [SnapFixtures.laptop, Self.external])

    @Test("With two displays, next and previous both go to the other one")
    func twoDisplaysSwap() {
        let leftHalfOfLaptop = CGRect(x: 0, y: 33, width: 756, height: 949)
        let leftHalfOfExternal = CGRect(x: -1920, y: -98, width: 960, height: 1080)
        #expect(move(leftHalfOfLaptop, .nextDisplay, in: twoDisplays) == leftHalfOfExternal)
        #expect(move(leftHalfOfLaptop, .previousDisplay, in: twoDisplays) == leftHalfOfExternal)
        #expect(move(leftHalfOfExternal, .nextDisplay, in: twoDisplays) == leftHalfOfLaptop)
    }

    @Test(
        "A window filling the usable area fills the other display's usable area",
        arguments: [GapOptions.none, SnapFixtures.eightPointGaps]
    )
    func fullAreaMapsToFullArea(gaps: GapOptions) {
        let planner = SnapPlanner(gaps: gaps, options: SnapOptions())
        let window = SnapFixtures.laptop.usableFrame(gaps: gaps)
        let frame = planner.frame(for: .nextDisplay, variant: 0, window: window, layout: twoDisplays)
        #expect(frame == Self.external.usableFrame(gaps: gaps))
    }

    @Test("With one display there is nowhere to move", arguments: [SnapAction.nextDisplay, .previousDisplay])
    func singleDisplay(action: SnapAction) {
        let layout = ScreenLayout(displays: [SnapFixtures.laptop])
        #expect(move(CGRect(x: 100, y: 100, width: 400, height: 300), action, in: layout) == nil)
    }

    @Test("A neighbor with no usable area gives no frame")
    func destinationWithoutUsableArea() {
        // The largest allowed screen-edge gaps, 200 points, leave the
        // 1000-point middle display 600 × 600, but nothing of a 400-point one.
        let small = Display(
            id: DisplayID(rawValue: 23), name: "Small",
            frame: CGRect(x: 1000, y: 0, width: 400, height: 400),
            visibleFrame: CGRect(x: 1000, y: 0, width: 400, height: 400),
            isPrimary: false)
        let planner = SnapPlanner(gaps: GapOptions(inner: 0, screenEdge: EdgeInsets(all: 200)), options: SnapOptions())
        let onMiddle = CGRect(x: 300, y: 300, width: 400, height: 400)
        let layout = ScreenLayout(displays: [Self.middle, small])
        #expect(planner.frame(for: .nextDisplay, variant: 0, window: onMiddle, layout: layout) == nil)
    }
}
