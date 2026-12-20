import CoreGraphics
import Testing

@testable import RutaCore

@Suite("Coordinate conversion")
struct CoordinateConversionTests {
    /// A 1512×982 primary display, like a 14" MacBook Pro.
    let primaryHeight: CGFloat = 982

    @Test("A rect at the AppKit bottom-left lands at the global bottom-left")
    func bottomLeftCorner() {
        let appKit = CGRect(x: 0, y: 0, width: 100, height: 50)
        let global = CoordinateConversion.globalRect(fromAppKit: appKit, primaryDisplayHeight: primaryHeight)
        #expect(global == CGRect(x: 0, y: 932, width: 100, height: 50))
    }

    @Test("The full primary display maps onto itself")
    func fullPrimaryDisplay() {
        let frame = CGRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(CoordinateConversion.globalRect(fromAppKit: frame, primaryDisplayHeight: primaryHeight) == frame)
    }

    @Test(
        "Secondary displays convert correctly wherever they sit",
        arguments: [
            // Above the primary display: AppKit y is positive, global y is negative.
            (CGRect(x: 0, y: 982, width: 1920, height: 1080), CGRect(x: 0, y: -1080, width: 1920, height: 1080)),
            // Left of the primary display, bottoms aligned.
            (CGRect(x: -1920, y: 0, width: 1920, height: 1080), CGRect(x: -1920, y: -98, width: 1920, height: 1080)),
            // Below the primary display.
            (CGRect(x: 200, y: -1080, width: 1920, height: 1080), CGRect(x: 200, y: 982, width: 1920, height: 1080)),
        ]
    )
    func secondaryDisplays(appKit: CGRect, expectedGlobal: CGRect) {
        #expect(
            CoordinateConversion.globalRect(fromAppKit: appKit, primaryDisplayHeight: primaryHeight) == expectedGlobal)
    }

    @Test("Converting there and back returns the original rect")
    func roundTrip() {
        let rects = [
            CGRect(x: 10, y: 20, width: 300, height: 400),
            CGRect(x: -1920, y: -98, width: 1920, height: 1080),
            CGRect(x: 1512, y: 500, width: 2560, height: 1440),
        ]
        for rect in rects {
            let global = CoordinateConversion.globalRect(fromAppKit: rect, primaryDisplayHeight: primaryHeight)
            #expect(CoordinateConversion.appKitRect(fromGlobal: global, primaryDisplayHeight: primaryHeight) == rect)
        }
    }

    @Test("Points flip on the y axis only")
    func points() {
        let point = CoordinateConversion.globalPoint(
            fromAppKit: CGPoint(x: 40, y: 82), primaryDisplayHeight: primaryHeight)
        #expect(point == CGPoint(x: 40, y: 900))
    }

    @Test("A point converted to AppKit and back is unchanged")
    func pointRoundTrip() {
        let global = CGPoint(x: -1200, y: 340)
        let appKit = CoordinateConversion.appKitPoint(fromGlobal: global, primaryDisplayHeight: primaryHeight)
        #expect(appKit == CGPoint(x: -1200, y: primaryHeight - 340))
        #expect(CoordinateConversion.globalPoint(fromAppKit: appKit, primaryDisplayHeight: primaryHeight) == global)
    }
}

@Suite("Edge insets")
struct EdgeInsetsTests {
    @Test("Insetting shrinks each side independently")
    func insetEachSide() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        let insets = EdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
        #expect(rect.inset(by: insets) == CGRect(x: 2, y: 1, width: 94, height: 96))
    }

    @Test("Insets larger than the rect give a zero size, never a negative one")
    func neverNegative() {
        let rect = CGRect(x: 0, y: 0, width: 10, height: 10)
        let result = rect.inset(by: EdgeInsets(all: 20))
        #expect(result.width == 0)
        #expect(result.height == 0)
    }
}

@Suite("Screen layout lookup")
struct ScreenLayoutLookupTests {
    // Primary 1512×982 laptop with a 1920×1080 external display to its left,
    // and a 2560×1440 display above it.
    let laptop = Display(
        id: DisplayID(rawValue: 1), name: "Built-in",
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 949),
        isPrimary: true)
    let left = Display(
        id: DisplayID(rawValue: 2), name: "Left",
        frame: CGRect(x: -1920, y: -98, width: 1920, height: 1080),
        visibleFrame: CGRect(x: -1920, y: -98, width: 1920, height: 1080),
        isPrimary: false)
    let above = Display(
        id: DisplayID(rawValue: 3), name: "Above",
        frame: CGRect(x: 0, y: -1440, width: 2560, height: 1440),
        visibleFrame: CGRect(x: 0, y: -1440, width: 2560, height: 1440),
        isPrimary: false)

    var layout: ScreenLayout { ScreenLayout(displays: [laptop, above, left]) }

    @Test("Displays are ordered left to right, then top to bottom")
    func spatialOrder() {
        #expect(layout.displays.map(\.id.rawValue) == [2, 3, 1])
        #expect(layout.primary?.id == laptop.id)
    }

    @Test("A point resolves to the display containing it")
    func displayContainingPoint() {
        #expect(layout.display(containing: CGPoint(x: 100, y: 100))?.id == laptop.id)
        #expect(layout.display(containing: CGPoint(x: -100, y: 100))?.id == left.id)
        #expect(layout.display(containing: CGPoint(x: 100, y: -100))?.id == above.id)
        #expect(layout.display(containing: CGPoint(x: 5000, y: 5000)) == nil)
    }

    @Test("A window belongs to the display it overlaps most")
    func displayForWindow() {
        // Mostly on the laptop, partly on the left display.
        let window = CGRect(x: -100, y: 100, width: 800, height: 600)
        #expect(layout.display(for: window)?.id == laptop.id)
    }

    @Test("An off-screen window belongs to the nearest display")
    func offScreenWindow() {
        // Right of the laptop and below the display above it, so on no display.
        let window = CGRect(x: 1700, y: 600, width: 200, height: 200)
        #expect(layout.display(containing: window.center) == nil)
        #expect(layout.display(for: window)?.id == laptop.id)
    }

    @Test("Next and previous display wrap around in spatial order")
    func neighbors() {
        #expect(layout.display(after: left)?.id == above.id)
        #expect(layout.display(after: laptop)?.id == left.id)
        #expect(layout.display(before: left)?.id == laptop.id)
    }

    @Test("With one display there is no next or previous display")
    func singleDisplay() {
        let single = ScreenLayout(displays: [laptop])
        #expect(single.display(after: laptop) == nil)
        #expect(single.display(before: laptop) == nil)
    }

    @Test("The usable frame is the visible frame minus the screen-edge gaps")
    func usableFrame() {
        let gaps = GapOptions(inner: 8, screenEdge: EdgeInsets(all: 10))
        #expect(laptop.usableFrame(gaps: gaps) == CGRect(x: 10, y: 43, width: 1492, height: 929))
    }
}
