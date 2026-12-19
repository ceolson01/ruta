import CoreGraphics
import Testing

@testable import RutaCore
@testable import RutaPlatform

@Suite("NSScreen to ScreenLayout conversion")
struct ScreenLayoutConversionTests {
    /// A 1512×982 laptop display in AppKit coordinates, with a 33-point menu
    /// bar at the top and a 70-point Dock at the bottom.
    static let laptop = ScreenDescription(
        displayID: DisplayID(rawValue: 1), name: "Built-in Retina Display",
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 70, width: 1512, height: 879))

    /// A 1920×1080 display to the left of the laptop, bottoms aligned, with
    /// its own menu bar.
    static let leftExternal = ScreenDescription(
        displayID: DisplayID(rawValue: 2), name: "DELL U2720Q",
        frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: -1920, y: 0, width: 1920, height: 1047))

    /// A 2560×1440 display above the laptop.
    static let aboveExternal = ScreenDescription(
        displayID: DisplayID(rawValue: 3), name: "LG UltraFine",
        frame: CGRect(x: 0, y: 982, width: 2560, height: 1440),
        visibleFrame: CGRect(x: 0, y: 982, width: 2560, height: 1407))

    @Test("The primary display's frame maps onto itself; its visible frame sits below the menu bar")
    func primaryOnly() throws {
        let layout = ScreenLayout(appKitScreens: [Self.laptop])
        let display = try #require(layout.displays.first)

        #expect(layout.displays.count == 1)
        #expect(display.frame == CGRect(x: 0, y: 0, width: 1512, height: 982))
        // 33 points of menu bar above, 70 of Dock below.
        #expect(display.visibleFrame == CGRect(x: 0, y: 33, width: 1512, height: 879))
        #expect(display.isPrimary)
        #expect(display.id == DisplayID(rawValue: 1))
        #expect(display.name == "Built-in Retina Display")
    }

    @Test("A display left of the primary converts into global coordinates")
    func leftDisplay() throws {
        let layout = ScreenLayout(appKitScreens: [Self.laptop, Self.leftExternal])
        let left = try #require(layout.displays.first { $0.id == DisplayID(rawValue: 2) })

        // Its top is 98 points above the primary's top, because it's taller.
        #expect(left.frame == CGRect(x: -1920, y: -98, width: 1920, height: 1080))
        #expect(left.visibleFrame == CGRect(x: -1920, y: -65, width: 1920, height: 1047))
        #expect(!left.isPrimary)
    }

    @Test("A display above the primary has negative global y")
    func aboveDisplay() throws {
        let layout = ScreenLayout(appKitScreens: [Self.laptop, Self.aboveExternal])
        let above = try #require(layout.displays.first { $0.id == DisplayID(rawValue: 3) })

        #expect(above.frame == CGRect(x: 0, y: -1440, width: 2560, height: 1440))
        #expect(above.visibleFrame == CGRect(x: 0, y: -1407, width: 2560, height: 1407))
    }

    @Test("Only the first screen is primary, wherever it sits in the spatial order")
    func onlyFirstIsPrimary() {
        let layout = ScreenLayout(appKitScreens: [Self.laptop, Self.leftExternal, Self.aboveExternal])

        #expect(layout.primary?.id == DisplayID(rawValue: 1))
        #expect(layout.displays.filter(\.isPrimary).count == 1)
        // ScreenLayout orders displays spatially, so the primary isn't first here.
        #expect(layout.displays.map(\.id.rawValue) == [2, 3, 1])
    }

    @Test("The primary display's height anchors the conversion even when the primary is left out")
    func primaryWithoutID() throws {
        let anonymousPrimary = ScreenDescription(
            displayID: nil, name: "Unknown", frame: Self.laptop.frame, visibleFrame: Self.laptop.visibleFrame)

        let layout = ScreenLayout(appKitScreens: [anonymousPrimary, Self.leftExternal])
        let left = try #require(layout.displays.first)

        #expect(layout.displays.count == 1)
        #expect(layout.primary == nil)
        #expect(left.frame == CGRect(x: -1920, y: -98, width: 1920, height: 1080))
    }

    @Test("No screens give an empty layout")
    func noScreens() {
        #expect(ScreenLayout(appKitScreens: []).displays.isEmpty)
    }
}
