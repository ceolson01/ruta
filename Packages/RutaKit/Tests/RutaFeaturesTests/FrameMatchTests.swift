import CoreGraphics
import Testing

@testable import RutaFeatures

@Suite("Frame match")
struct FrameMatchTests {
    let frame = CGRect(x: 100, y: 100, width: 600, height: 400)

    @Test("Still where Ruta left it: each edge within 2 points")
    func whereRutaLeftIt() {
        #expect(FrameMatch.matches(frame.offsetBy(dx: 2, dy: -2), frame))
        #expect(!FrameMatch.matches(frame.offsetBy(dx: 3, dy: 0), frame))
    }

    @Test("Whether Ruta's size would change the window: within 2 points is the same size")
    func sameSizeAsRutas() {
        #expect(FrameMatch.matches(CGSize(width: 602, height: 398), frame.size))
        #expect(!FrameMatch.matches(CGSize(width: 603, height: 400), frame.size))
    }

    @Test("Two reports of one window's size: rounding is the same size, a point is a resize")
    func reportsOfOneWindow() {
        #expect(FrameMatch.reportsSameSize(frame.size, CGSize(width: 600.5, height: 399.5)))
        #expect(!FrameMatch.reportsSameSize(frame.size, CGSize(width: 601, height: 400)))
        #expect(!FrameMatch.reportsSameSize(frame.size, CGSize(width: 600, height: 399)))
    }
}
