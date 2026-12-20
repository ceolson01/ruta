import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Snap zones: hit test")
struct SnapZoneHitTestTests {
    /// A 1920×1080 main display with a 25-point menu bar.
    static let main = Display(
        id: DisplayID(rawValue: 1), name: "Main",
        frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 0, y: 25, width: 1920, height: 1055),
        isPrimary: true)

    /// A display to the right of the main one, without a menu bar.
    static let right = Display(
        id: DisplayID(rawValue: 2), name: "Right",
        frame: CGRect(x: 1920, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 1920, y: 0, width: 1920, height: 1080),
        isPrimary: false)

    /// A shorter display to the right of the main one, level with its top.
    static let shortRight = Display(
        id: DisplayID(rawValue: 3), name: "Short",
        frame: CGRect(x: 1920, y: 0, width: 1000, height: 600),
        visibleFrame: CGRect(x: 1920, y: 0, width: 1000, height: 600),
        isPrimary: false)

    /// A display above the main one, covering its whole top edge.
    static let above = Display(
        id: DisplayID(rawValue: 4), name: "Above",
        frame: CGRect(x: 0, y: -1080, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 0, y: -1080, width: 1920, height: 1080),
        isPrimary: false)

    let test = SnapZoneHitTest.standard
    let alone = ScreenLayout(displays: [Self.main])
    let all = Set(SnapZone.allCases)

    func zone(
        at x: CGFloat, _ y: CGFloat, in layout: ScreenLayout? = nil, zones: Set<SnapZone>? = nil
    ) -> SnapZone? {
        test.hit(at: CGPoint(x: x, y: y), in: layout ?? alone, zones: zones ?? all)?.zone
    }

    // MARK: Edges

    @Test("A pointer pushed against an edge is in that edge's zone")
    func pinnedEdges() {
        #expect(zone(at: 0, 540) == .leftEdge)
        #expect(zone(at: 1919, 540) == .rightEdge)
        #expect(zone(at: 1919.5, 540) == .rightEdge)
        #expect(zone(at: 960, 0) == .topEdge)
    }

    @Test("The bands are five points deep")
    func bandDepth() {
        #expect(zone(at: 4.9, 540) == .leftEdge)
        #expect(zone(at: 5, 540) == nil)
        #expect(zone(at: 1915, 540) == .rightEdge)
        #expect(zone(at: 1914.9, 540) == nil)
    }

    @Test("Anywhere in the menu bar is the top edge, and just below it isn't")
    func menuBarIsTopEdge() {
        #expect(zone(at: 960, 12) == .topEdge)
        #expect(zone(at: 960, 24.9) == .topEdge)
        #expect(zone(at: 960, 25) == nil)
    }

    @Test("Without a menu bar, the top band is as deep as the others")
    func topBandWithoutMenuBar() {
        let layout = ScreenLayout(displays: [Self.right])
        #expect(zone(at: 2880, 4, in: layout) == .topEdge)
        #expect(zone(at: 2880, 5, in: layout) == nil)
    }

    @Test("The bottom edge has no zone of its own")
    func noBottomEdge() {
        #expect(zone(at: 960, 1079) == nil)
    }

    @Test("The middle of the screen is in no zone")
    func middle() {
        #expect(zone(at: 960, 540) == nil)
    }

    // MARK: Corners

    @Test("The very corners are corner zones")
    func pinnedCorners() {
        #expect(zone(at: 0, 0) == .topLeftCorner)
        #expect(zone(at: 1919, 0) == .topRightCorner)
        #expect(zone(at: 0, 1079) == .bottomLeftCorner)
        #expect(zone(at: 1919, 1079) == .bottomRightCorner)
    }

    @Test("A corner reaches 25 points along the top and bottom bands")
    func cornerReachAcross() {
        #expect(zone(at: 24.9, 0) == .topLeftCorner)
        #expect(zone(at: 25, 0) == .topEdge)
        #expect(zone(at: 1895, 0) == .topRightCorner)
        #expect(zone(at: 1894.9, 0) == .topEdge)
        #expect(zone(at: 24.9, 1079) == .bottomLeftCorner)
        #expect(zone(at: 25, 1079) == nil)
    }

    @Test("Along the side bands a top corner reaches 20 points below the menu bar")
    func cornerReachDown() {
        #expect(zone(at: 0, 44.9) == .topLeftCorner)
        #expect(zone(at: 0, 45) == .leftEdge)
        #expect(zone(at: 1919, 44.9) == .topRightCorner)
        #expect(zone(at: 0, 1055) == .bottomLeftCorner)
        #expect(zone(at: 0, 1054.9) == .leftEdge)
    }

    @Test("A corner's reach outside the bands is in no zone")
    func cornerNeedsABand() {
        #expect(zone(at: 10, 40) == nil)
        #expect(zone(at: 10, 1070) == nil)
    }

    // MARK: Zones turned off

    @Test("A corner turned off gives its place to the edges")
    func cornerOffFallsBackToEdges() {
        let zones = all.subtracting([.topLeftCorner])
        #expect(zone(at: 0, 0, zones: zones) == .topEdge)
        #expect(zone(at: 20, 0, zones: zones) == .topEdge)
        #expect(zone(at: 0, 40, zones: zones) == .leftEdge)
    }

    @Test("A bottom corner turned off gives its side band to the edge, and the bottom to nothing")
    func bottomCornerOff() {
        let zones = all.subtracting([.bottomLeftCorner])
        #expect(zone(at: 0, 1070, zones: zones) == .leftEdge)
        #expect(zone(at: 10, 1079, zones: zones) == nil)
    }

    @Test("An edge turned off is in no zone, and its corners stay")
    func edgeOff() {
        let zones = all.subtracting([.leftEdge])
        #expect(zone(at: 0, 540, zones: zones) == nil)
        #expect(zone(at: 0, 0, zones: zones) == .topLeftCorner)
    }

    @Test("With every zone off, nothing is hit")
    func allOff() {
        #expect(zone(at: 0, 0, zones: []) == nil)
        #expect(zone(at: 960, 0, zones: []) == nil)
    }

    // MARK: Displays

    @Test("The hit names the display under the pointer")
    func namesDisplay() {
        let layout = ScreenLayout(displays: [Self.main, Self.right])
        let hit = test.hit(at: CGPoint(x: 3839, y: 540), in: layout, zones: all)
        #expect(hit == SnapZoneHit(zone: .rightEdge, display: Self.right))
    }

    @Test("An edge shared with another display has no zone on either side")
    func sharedEdge() {
        let layout = ScreenLayout(displays: [Self.main, Self.right])
        #expect(zone(at: 1919, 540, in: layout) == nil)
        #expect(zone(at: 1920, 540, in: layout) == nil)
        #expect(zone(at: 0, 540, in: layout) == .leftEdge)
        #expect(zone(at: 3839, 540, in: layout) == .rightEdge)
    }

    @Test("Beside a shorter display, the rest of the edge still snaps")
    func partlySharedEdge() {
        let layout = ScreenLayout(displays: [Self.main, Self.shortRight])
        #expect(zone(at: 1919, 300, in: layout) == nil)
        #expect(zone(at: 1919, 800, in: layout) == .rightEdge)
        #expect(zone(at: 1919, 1079, in: layout) == .bottomRightCorner)
    }

    @Test("Corners beside a shared edge are reached along the top band")
    func cornersBesideSharedEdge() {
        let layout = ScreenLayout(displays: [Self.main, Self.right])
        #expect(zone(at: 1910, 0, in: layout) == .topRightCorner)
        #expect(zone(at: 1919, 40, in: layout) == nil)
        let hit = test.hit(at: CGPoint(x: 1930, y: 0), in: layout, zones: all)
        #expect(hit == SnapZoneHit(zone: .topLeftCorner, display: Self.right))
    }

    @Test("A top edge shared with a display above has no zone, even in the menu bar")
    func sharedTopEdge() {
        let layout = ScreenLayout(displays: [Self.main, Self.above])
        #expect(zone(at: 960, 0, in: layout) == nil)
        #expect(zone(at: 960, 20, in: layout) == nil)
        #expect(zone(at: 0, 40, in: layout) == .topLeftCorner)
    }

    @Test("A point on no display is in no zone")
    func offEveryDisplay() {
        #expect(zone(at: -10, 540) == nil)
        #expect(zone(at: 960, 2000) == nil)
    }
}
