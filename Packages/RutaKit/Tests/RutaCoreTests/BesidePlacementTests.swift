import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Placing a window beside another")
struct BesidePlacementTests {
    /// A 2560×1415 visible frame below a 25-point menu bar, like a 27" display.
    let wideArea = CGRect(x: 0, y: 25, width: 2560, height: 1415)
    /// A 1512×945 visible frame, like a 14" MacBook Pro.
    let laptopArea = CGRect(x: 0, y: 37, width: 1512, height: 945)
    /// The onboarding window's size.
    let size = CGSize(width: 520, height: 380)
    let gap: CGFloat = 16

    @Test("Goes to the right of the anchor when there's room, tops aligned")
    func rightWhenItFits() {
        let anchor = CGRect(x: 800, y: 200, width: 740, height: 625)
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: wideArea, gap: gap)
        #expect(origin == CGPoint(x: 1556, y: 200))
    }

    @Test("Goes to the left when only the left has room")
    func leftWhenOnlyLeftFits() {
        let anchor = CGRect(x: 1700, y: 300, width: 740, height: 625)
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: wideArea, gap: gap)
        #expect(origin == CGPoint(x: 1164, y: 300))
    }

    @Test("Without room on either side, sits against the edge with more room")
    func edgeWithMoreRoom() {
        // 300 points free on the left and 472 on the right: too little for
        // 520 plus the gaps on either side, and the right has more.
        let anchor = CGRect(x: 300, y: 100, width: 740, height: 625)
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: laptopArea, gap: gap)
        #expect(origin == CGPoint(x: 976, y: 100))
    }

    @Test("Prefers the left edge when the left has more room")
    func leftEdgeWhenLeftHasMoreRoom() {
        // 500 points free on the left, 272 on the right.
        let anchor = CGRect(x: 500, y: 100, width: 740, height: 625)
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: laptopArea, gap: gap)
        #expect(origin == CGPoint(x: 16, y: 100))
    }

    @Test("A centered anchor with no room beside it sends the window to the right edge")
    func tieGoesRight() {
        let anchor = CGRect(x: 386, y: 150, width: 740, height: 625)
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: laptopArea, gap: gap)
        #expect(origin == CGPoint(x: 976, y: 150))
    }

    @Test("Moves down to stay below the top of the area")
    func clampsToTop() {
        let anchor = CGRect(x: 800, y: 0, width: 740, height: 625)
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: wideArea, gap: gap)
        #expect(origin.y == 41)
    }

    @Test("Moves up to keep its bottom inside the area")
    func clampsToBottom() {
        let anchor = CGRect(x: 800, y: 1200, width: 740, height: 200)
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: wideArea, gap: gap)
        // The area's bottom (1440), less the gap and the window's height.
        #expect(origin.y == 1044)
    }

    @Test("A window bigger than the area keeps its top-left corner inside it")
    func tooBigForArea() {
        let tiny = CGRect(x: 100, y: 50, width: 400, height: 300)
        let anchor = CGRect(x: 150, y: 60, width: 200, height: 200)
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: tiny, gap: gap)
        #expect(origin == CGPoint(x: 116, y: 66))
    }

    @Test("Works on a display left of and above the primary one")
    func negativeCoordinates() {
        let area = CGRect(x: -1920, y: -1080, width: 1920, height: 1055)
        let anchor = CGRect(x: -1700, y: -1000, width: 740, height: 625)
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: area, gap: gap)
        #expect(origin == CGPoint(x: -944, y: -1000))
    }

    @Test("Rounds to whole points")
    func rounds() {
        let anchor = CGRect(x: 800.4, y: 200.6, width: 740, height: 625)
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: wideArea, gap: gap)
        #expect(origin == CGPoint(x: 1556, y: 201))
    }
    // MARK: Before the anchor is there

    @Test("Moves aside to the right edge, at the same height")
    func aside() {
        let frame = CGRect(origin: CGPoint(x: 1020, y: 500), size: size)
        let origin = BesidePlacement.originAside(for: frame, within: wideArea, gap: gap)
        #expect(origin == CGPoint(x: 2024, y: 500))
        // Clear of a System Settings window in the middle.
        #expect(origin.x > wideArea.midX + 740 / 2)
    }

    @Test("Moving aside keeps the window inside the area")
    func asideStaysInside() {
        let low = CGRect(origin: CGPoint(x: 400, y: 900), size: size)
        #expect(BesidePlacement.originAside(for: low, within: laptopArea, gap: gap) == CGPoint(x: 976, y: 586))
        let high = CGRect(origin: CGPoint(x: 400, y: 0), size: size)
        #expect(BesidePlacement.originAside(for: high, within: laptopArea, gap: gap) == CGPoint(x: 976, y: 53))
    }

    @Test("Moving aside a window bigger than the area keeps its top-left corner inside it")
    func asideTooBig() {
        let tiny = CGRect(x: 100, y: 50, width: 400, height: 300)
        let frame = CGRect(origin: CGPoint(x: 120, y: 60), size: size)
        #expect(BesidePlacement.originAside(for: frame, within: tiny, gap: gap) == CGPoint(x: 116, y: 66))
    }
}
