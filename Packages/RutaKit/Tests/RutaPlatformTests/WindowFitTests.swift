import CoreGraphics
import Testing

@testable import RutaPlatform

@Suite("Fitting a window into its target")
struct WindowFitTests {
    let target = CGRect(x: 100, y: 200, width: 600, height: 400)

    @Test(
        "A window falls short only when it's smaller by more than the tolerance",
        arguments: [
            (CGSize(width: 600, height: 400), false),
            (CGSize(width: 599.5, height: 400), false),
            (CGSize(width: 600, height: 399.2), false),
            (CGSize(width: 598, height: 400), true),
            (CGSize(width: 600, height: 380), true),
            (CGSize(width: 300, height: 200), true),
            (CGSize(width: 800, height: 500), false),
        ]
    )
    func fallsShort(size: CGSize, expected: Bool) {
        #expect(WindowFit.fallsShort(size, of: target) == expected)
    }

    @Test("A window smaller on both axes is centered on both")
    func centeredBothAxes() {
        let origin = WindowFit.origin(for: CGSize(width: 595, height: 392), centeredIn: target)
        #expect(origin == CGPoint(x: 102.5, y: 204))
    }

    @Test("A window smaller on one axis is centered on that axis only")
    func centeredOneAxis() {
        #expect(WindowFit.origin(for: CGSize(width: 500, height: 400), centeredIn: target) == CGPoint(x: 150, y: 200))
        #expect(WindowFit.origin(for: CGSize(width: 600, height: 300), centeredIn: target) == CGPoint(x: 100, y: 250))
    }

    @Test("A window larger than the target stays at the target's edge on that axis")
    func oversized() {
        // Wider than the target (a minimum width), but shorter.
        let origin = WindowFit.origin(for: CGSize(width: 900, height: 300), centeredIn: target)
        #expect(origin == CGPoint(x: 100, y: 250))
    }

    @Test("A window that fits exactly sits at the target's origin")
    func exactFit() {
        #expect(WindowFit.origin(for: target.size, centeredIn: target) == target.origin)
    }

    @Test("Centering works for targets on displays left of or above the primary")
    func negativeCoordinates() {
        let target = CGRect(x: -1920, y: -1080, width: 960, height: 1080)
        let origin = WindowFit.origin(for: CGSize(width: 940, height: 1060), centeredIn: target)
        #expect(origin == CGPoint(x: -1910, y: -1070))
    }
}
