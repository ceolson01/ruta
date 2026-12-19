import CoreGraphics
import Testing

@testable import RutaCore

/// Larger and smaller on a 1920×1080 area with the default 30-point step.
/// Their minimum size there is 480×270, a quarter of the area.
@Suite("Snap resize: larger and smaller")
struct SnapResizeTests {
    let area = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    let larger = WindowResize(direction: .larger, step: 30)
    let smaller = WindowResize(direction: .smaller, step: 30)

    @Test(
        "Larger moves every free edge out by one step; edges on the area's edge stay pinned",
        arguments: [
            // Floating: grows on all four sides, keeping its center.
            (CGRect(x: 500, y: 300, width: 800, height: 400), CGRect(x: 470, y: 270, width: 860, height: 460)),
            // Left half: pinned left, top and bottom, so it grows rightward.
            (CGRect(x: 0, y: 0, width: 960, height: 1080), CGRect(x: 0, y: 0, width: 990, height: 1080)),
            // Right half: grows leftward.
            (CGRect(x: 960, y: 0, width: 960, height: 1080), CGRect(x: 930, y: 0, width: 990, height: 1080)),
            // Top half: grows downward.
            (CGRect(x: 0, y: 0, width: 1920, height: 540), CGRect(x: 0, y: 0, width: 1920, height: 570)),
            // Top-left quarter: grows right and down.
            (CGRect(x: 0, y: 0, width: 960, height: 540), CGRect(x: 0, y: 0, width: 990, height: 570)),
            // Bottom-right quarter: grows left and up.
            (CGRect(x: 960, y: 540, width: 960, height: 540), CGRect(x: 930, y: 510, width: 990, height: 570)),
            // Maximized: nowhere to grow.
            (CGRect(x: 0, y: 0, width: 1920, height: 1080), CGRect(x: 0, y: 0, width: 1920, height: 1080)),
        ]
    )
    func largerAnchorsTouchingEdges(window: CGRect, expected: CGRect) {
        #expect(larger.frame(resizing: window, in: area) == expected)
    }

    @Test(
        "Smaller moves every free edge in by one step; edges on the area's edge stay pinned",
        arguments: [
            // Floating: shrinks on all four sides, keeping its center.
            (CGRect(x: 500, y: 300, width: 800, height: 400), CGRect(x: 530, y: 330, width: 740, height: 340)),
            // Left half: keeps its full height and shrinks from the right.
            (CGRect(x: 0, y: 0, width: 960, height: 1080), CGRect(x: 0, y: 0, width: 930, height: 1080)),
            // Top half: keeps its full width and shrinks from the bottom.
            (CGRect(x: 0, y: 0, width: 1920, height: 540), CGRect(x: 0, y: 0, width: 1920, height: 510)),
            // Top-left quarter: shrinks toward its corner.
            (CGRect(x: 0, y: 0, width: 960, height: 540), CGRect(x: 0, y: 0, width: 930, height: 510)),
        ]
    )
    func smallerAnchorsTouchingEdges(window: CGRect, expected: CGRect) {
        #expect(smaller.frame(resizing: window, in: area) == expected)
    }

    @Test("Smaller shrinks a maximized window about its center, since every edge is pinned")
    func smallerUnpinsMaximized() {
        #expect(smaller.frame(resizing: area, in: area) == CGRect(x: 30, y: 30, width: 1860, height: 1020))
    }

    @Test("Larger stops at the area's edges")
    func largerClampsToArea() {
        // 10 points from the left edge: that edge can only move 10.
        let window = CGRect(x: 10, y: 500, width: 400, height: 300)
        #expect(larger.frame(resizing: window, in: area) == CGRect(x: 0, y: 470, width: 440, height: 360))
    }

    @Test("A window partly outside the area is pulled in before it grows")
    func largerFitsFirst() {
        let window = CGRect(x: -50, y: 100, width: 400, height: 300)
        #expect(larger.frame(resizing: window, in: area) == CGRect(x: 0, y: 70, width: 430, height: 360))
    }

    @Test("An edge within a point of the area's edge counts as touching it")
    func touchTolerance() {
        let touching = CGRect(x: 1, y: 100, width: 400, height: 300)
        let notTouching = CGRect(x: 2, y: 100, width: 400, height: 300)
        #expect(larger.frame(resizing: touching, in: area) == CGRect(x: 1, y: 70, width: 430, height: 360))
        #expect(larger.frame(resizing: notTouching, in: area) == CGRect(x: 0, y: 70, width: 432, height: 360))
    }

    @Test("Smaller stops at the minimum size, splitting what's left between the free edges")
    func smallerStopsAtMinimum() {
        // 20 points wider and 30 points taller than the 480×270 minimum.
        let window = CGRect(x: 500, y: 300, width: 500, height: 300)
        let once = smaller.frame(resizing: window, in: area)
        #expect(once == CGRect(x: 510, y: 315, width: 480, height: 270))
        #expect(smaller.frame(resizing: once, in: area) == once)
    }

    @Test("A pinned window stops at the minimum width from its free side")
    func smallerPinnedStopsAtMinimum() {
        let window = CGRect(x: 0, y: 0, width: 490, height: 1080)
        #expect(smaller.frame(resizing: window, in: area) == CGRect(x: 0, y: 0, width: 480, height: 1080))
    }

    @Test("Smaller never makes a window that's already below the minimum bigger")
    func smallerKeepsTinyWindows() {
        let window = CGRect(x: 100, y: 100, width: 150, height: 100)
        #expect(smaller.frame(resizing: window, in: area) == window)
    }

    @Test("Pressing smaller repeatedly ends at the minimum size, centered")
    func smallerConverges() {
        var window = area
        for _ in 0..<100 {
            window = smaller.frame(resizing: window, in: area)
        }
        #expect(window == CGRect(x: 720, y: 405, width: 480, height: 270))
    }

    @Test(
        "The minimum size is a quarter of the area, but at least 200×150",
        arguments: [
            (CGSize(width: 1920, height: 1080), CGSize(width: 480, height: 270)),
            (CGSize(width: 640, height: 480), CGSize(width: 200, height: 150)),
            (CGSize(width: 1000, height: 400), CGSize(width: 250, height: 150)),
        ]
    )
    func minimumSize(areaSize: CGSize, expected: CGSize) {
        #expect(WindowResize.minimumSize(in: CGRect(origin: .zero, size: areaSize)) == expected)
    }

    @Test("A negative step counts as zero")
    func negativeStep() {
        let window = CGRect(x: 500, y: 300, width: 800, height: 400)
        #expect(WindowResize(direction: .larger, step: -30).frame(resizing: window, in: area) == window)
        #expect(WindowResize(direction: .smaller, step: -30).frame(resizing: window, in: area) == window)
    }
}
