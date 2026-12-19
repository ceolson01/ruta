import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Target display rule")
struct TargetDisplayRuleTests {
    typealias F = Fixtures

    let both = ScreenLayout(displays: [F.mainDisplay, F.sideDisplay])
    let onMain = F.snapshot(1, at: F.cascadeFrame(1, on: F.mainDisplay))
    let onSide = F.snapshot(2, at: F.cascadeFrame(2, on: F.sideDisplay))

    @Test("The focused window's display wins, whatever the windows to tile")
    func focusedWindowDecides() {
        let rule = TargetDisplayRule(layout: both, focusedWindowFrame: onSide.frame)
        #expect(rule.targetDisplay(for: [onMain]) == F.sideDisplay)
        #expect(rule.targetDisplay(for: []) == F.sideDisplay)
    }

    @Test("Without a focused window, the first (frontmost) window's display wins")
    func frontmostWindowDecides() {
        let rule = TargetDisplayRule(layout: both, focusedWindowFrame: nil)
        #expect(rule.targetDisplay(for: [onSide, onMain]) == F.sideDisplay)
        #expect(rule.targetDisplay(for: [onMain, onSide]) == F.mainDisplay)
    }

    @Test("No focused window and no windows: no target")
    func nothingToGoBy() {
        let rule = TargetDisplayRule(layout: both, focusedWindowFrame: nil)
        #expect(rule.targetDisplay(for: []) == nil)
    }

    @Test("No displays: no target, even with a focused window")
    func noDisplays() {
        let rule = TargetDisplayRule(layout: ScreenLayout(displays: []), focusedWindowFrame: onMain.frame)
        #expect(rule.targetDisplay(for: [onMain]) == nil)
    }

    @Test("A focused window off every display counts as on the nearest one")
    func focusedOffScreen() {
        let farRight = CGRect(x: 5000, y: 100, width: 400, height: 300)
        let rule = TargetDisplayRule(layout: both, focusedWindowFrame: farRight)
        #expect(rule.targetDisplay(for: [onMain]) == F.sideDisplay)
    }

    @Test("A display's windows are those mostly on it, in the order given")
    func windowsOnDisplay() {
        let straddlingMostlyMain = F.snapshot(3, at: CGRect(x: 1500, y: 100, width: 600, height: 400))
        let straddlingMostlySide = F.snapshot(4, at: CGRect(x: 1800, y: 100, width: 600, height: 400))
        let windows = [onSide, straddlingMostlySide, onMain, straddlingMostlyMain]
        let rule = TargetDisplayRule(layout: both, focusedWindowFrame: nil)
        #expect(rule.windows(windows, on: F.mainDisplay).map(\.id.rawValue) == [1, 3])
        #expect(rule.windows(windows, on: F.sideDisplay).map(\.id.rawValue) == [2, 4])
    }
}
