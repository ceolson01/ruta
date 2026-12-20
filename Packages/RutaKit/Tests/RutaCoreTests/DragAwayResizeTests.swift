import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Giving a dragged window its size back")
struct DragAwayResizeTests {
    /// A window snapped to the left half of a 1920×1080 display, below a
    /// 25-point menu bar.
    let leftHalf = CGRect(x: 0, y: 25, width: 960, height: 1055)

    /// Where `offset` (from the top-left corner) is on screen, in `frame`.
    func grabPoint(_ offset: CGPoint, in frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + offset.x, y: frame.minY + offset.y)
    }

    @Test("Across, the grabbed point keeps its place in proportion")
    func proportionalAcross() {
        // Grabbed a quarter of the way along the title bar.
        let offset = CGPoint(x: 240, y: 12)
        let frame = DragAwayResize.frame(resizing: leftHalf, to: CGSize(width: 700, height: 500), grabbedAt: offset)
        // A quarter of 700 is 175, so the left edge is 175 left of the
        // grab, which is at x 240.
        #expect(frame.minX == 65)
        #expect(frame.size == CGSize(width: 700, height: 500))
    }

    @Test("Down, the top edge stays put, so the title bar stays under the pointer")
    func keepsDistanceFromTop() {
        let offset = CGPoint(x: 480, y: 14)
        let frame = DragAwayResize.frame(resizing: leftHalf, to: CGSize(width: 700, height: 500), grabbedAt: offset)
        #expect(frame.minY == leftHalf.minY)
    }

    @Test(
        "The grabbed point stays under the pointer",
        arguments: [
            CGSize(width: 700, height: 500), CGSize(width: 1400, height: 900), CGSize(width: 320, height: 240),
        ])
    func grabStaysUnderPointer(size: CGSize) {
        let offset = CGPoint(x: 600, y: 10)
        let grab = grabPoint(offset, in: leftHalf)
        let frame = DragAwayResize.frame(resizing: leftHalf, to: size, grabbedAt: offset)
        // The same fraction of the way across the new frame is where the
        // pointer is, give or take the half point the origin is rounded by.
        let fractionAcross = offset.x / leftHalf.width
        #expect(abs(frame.minX + fractionAcross * frame.width - grab.x) <= 0.5)
        #expect(grab.y - frame.minY == offset.y)
    }

    @Test("A grab further down than the new height reaches keeps the grabbed point on the bottom edge")
    func clampsToNewHeight() {
        // Grabbed 400 points down (a toolbar, say), and the window's own
        // height is only 300.
        let offset = CGPoint(x: 480, y: 400)
        let grab = grabPoint(offset, in: leftHalf)
        let frame = DragAwayResize.frame(resizing: leftHalf, to: CGSize(width: 600, height: 300), grabbedAt: offset)
        #expect(frame.maxY == grab.y)
        #expect(frame.minY == grab.y - 300)
        #expect(frame.height == 300)
    }

    @Test("Given the size it already has, the window stays where it is")
    func sameSize() {
        let window = CGRect(x: 300, y: 200, width: 800, height: 600)
        let frame = DragAwayResize.frame(resizing: window, to: window.size, grabbedAt: CGPoint(x: 123, y: 9))
        #expect(frame == window)
    }

    @Test("A larger size grows away from the grabbed point on both sides")
    func largerSize() {
        // A window tiled into a 400×300 cell, grabbed three quarters of the
        // way along, whose own size is 800×600.
        let tile = CGRect(x: 1000, y: 100, width: 400, height: 300)
        let offset = CGPoint(x: 300, y: 12)
        let frame = DragAwayResize.frame(resizing: tile, to: CGSize(width: 800, height: 600), grabbedAt: offset)
        // The grab is at x 1300; three quarters of 800 is 600.
        #expect(frame == CGRect(x: 700, y: 100, width: 800, height: 600))
    }

    @Test("The origin is rounded to whole points, also left of the primary display")
    func roundsOrigin() {
        // A display to the left of the primary one has negative x.
        let window = CGRect(x: -1500, y: 40, width: 300, height: 200)
        // A third of the way along: a third of 500 isn't a whole number.
        let frame = DragAwayResize.frame(
            resizing: window, to: CGSize(width: 500, height: 400), grabbedAt: CGPoint(x: 100, y: 10))
        // -1400 - 166.67 = -1566.67, rounded to -1567.
        #expect(frame == CGRect(x: -1567, y: 40, width: 500, height: 400))
    }

    @Test("A grab outside the window is taken as the nearest edge")
    func grabOutsideWindow() {
        let window = CGRect(x: 100, y: 100, width: 400, height: 300)
        let leftOfWindow = DragAwayResize.frame(
            resizing: window, to: CGSize(width: 200, height: 200), grabbedAt: CGPoint(x: -20, y: -5))
        // The left edge and top edge go to the grab point.
        #expect(leftOfWindow == CGRect(x: 80, y: 95, width: 200, height: 200))

        let rightOfWindow = DragAwayResize.frame(
            resizing: window, to: CGSize(width: 200, height: 200), grabbedAt: CGPoint(x: 450, y: 10))
        // The right edge goes to the grab point.
        #expect(rightOfWindow.maxX == 550)
    }
}
