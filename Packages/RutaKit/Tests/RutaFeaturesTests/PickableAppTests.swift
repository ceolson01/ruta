import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Pickable apps")
struct PickableAppTests {
    typealias F = Fixtures

    /// A second Terminal process: the same app, so the same row.
    static let otherTerminal = RunningApplication(pid: 102, bundleID: "com.apple.Terminal", name: "Terminal")
    /// An app without a bundle identifier, which no tile scope can name.
    static let bareTool = RunningApplication(pid: 404, bundleID: nil, name: "tool")

    let mainOnly = ScreenLayout(displays: [F.mainDisplay])
    let both = ScreenLayout(displays: [F.mainDisplay, F.sideDisplay])

    func window(_ id: UInt32, _ app: RunningApplication, on display: Display = F.mainDisplay) -> WindowSnapshot {
        F.snapshot(id, app, at: F.cascadeFrame(id, on: display))
    }

    func apps(
        _ windows: [WindowSnapshot], ignoring ignored: Set<String> = [], layout: ScreenLayout? = nil,
        focused: WindowSnapshot?
    ) -> [PickableApp] {
        let rule = TargetDisplayRule(layout: layout ?? mainOnly, focusedWindowFrame: focused?.frame)
        return PickableApp.apps(owning: windows, ignoring: ignored, on: rule)
    }

    // MARK: Rows

    @Test("One row per app, in the order of each app's frontmost window, counting its windows")
    func rowsInFrontToBackOrder() {
        let windows = [
            window(1, F.terminal), window(3, F.chrome), window(2, F.terminal), window(5, F.notes),
            window(4, F.chrome),
        ]
        #expect(
            apps(windows, focused: windows[0]) == [
                PickableApp(bundleID: "com.apple.Terminal", name: "Terminal", windowCount: 2),
                PickableApp(bundleID: "com.google.Chrome", name: "Chrome", windowCount: 2),
                PickableApp(bundleID: "com.apple.Notes", name: "Notes", windowCount: 1),
            ])
    }

    @Test("Two processes of one app are one row, since tiling matches by bundle identifier")
    func processesGroupedByBundleID() {
        let windows = [window(1, F.terminal), window(2, Self.otherTerminal), window(3, F.notes)]
        let rows = apps(windows, focused: windows[0])
        #expect(rows.map(\.bundleID) == ["com.apple.Terminal", "com.apple.Notes"])
        #expect(rows.first?.windowCount == 2)
    }

    @Test("Apps without a bundle identifier are left out")
    func noBundleID() {
        let windows = [window(1, Self.bareTool), window(2, F.notes)]
        #expect(apps(windows, focused: windows[0]).map(\.bundleID) == ["com.apple.Notes"])
    }

    @Test("Ignored apps are left out")
    func ignoredApps() {
        let windows = [window(1, F.terminal), window(2, F.chrome), window(3, F.notes)]
        let rows = apps(windows, ignoring: ["com.google.Chrome"], focused: windows[0])
        #expect(rows.map(\.bundleID) == ["com.apple.Terminal", "com.apple.Notes"])
    }

    @Test("No windows, or no displays: no rows")
    func nothingToOffer() {
        #expect(apps([], focused: nil).isEmpty)
        let windows = [window(1, F.terminal)]
        #expect(apps(windows, layout: ScreenLayout(displays: []), focused: windows[0]).isEmpty)
    }

    // MARK: Target display

    @Test("With a focused window, only its display's windows are listed and counted")
    func focusedDisplayOnly() {
        let windows = [
            window(1, F.terminal), window(3, F.chrome, on: F.sideDisplay), window(2, F.terminal, on: F.sideDisplay),
            window(5, F.notes),
        ]
        #expect(
            apps(windows, layout: both, focused: windows[0]) == [
                PickableApp(bundleID: "com.apple.Terminal", name: "Terminal", windowCount: 1),
                PickableApp(bundleID: "com.apple.Notes", name: "Notes", windowCount: 1),
            ])
    }

    @Test("With a focused window, rows follow each app's frontmost window on that display")
    func orderOnTargetDisplay() {
        // Chrome's frontmost window is on the side display, in front of
        // Terminal's; on the main display, Terminal's comes first.
        let windows = [
            window(3, F.chrome, on: F.sideDisplay), window(1, F.terminal), window(4, F.chrome),
        ]
        let rows = apps(windows, layout: both, focused: windows[1])
        #expect(rows.map(\.bundleID) == ["com.apple.Terminal", "com.google.Chrome"])
        #expect(rows.map(\.windowCount) == [1, 1])
    }

    @Test("Without a focused window, the frontmost window on offer picks the display")
    func frontmostWindowPicksDisplay() {
        let windows = [
            window(2, F.notes, on: F.sideDisplay), window(1, F.terminal), window(3, F.notes, on: F.sideDisplay),
        ]
        #expect(
            apps(windows, layout: both, focused: nil) == [
                PickableApp(bundleID: "com.apple.Notes", name: "Notes", windowCount: 2)
            ])
    }

    @Test("Without a focused window, an ignored app's window doesn't pick the display")
    func ignoredWindowDoesNotPickDisplay() {
        let windows = [window(3, F.chrome, on: F.sideDisplay), window(1, F.terminal)]
        let rows = apps(windows, ignoring: ["com.google.Chrome"], layout: both, focused: nil)
        #expect(rows.map(\.bundleID) == ["com.apple.Terminal"])
    }

    @Test("Without a focused window, an app whose frontmost window is on another display is left out")
    func appTiledElsewhereLeftOut() {
        // Tiling Chrome alone would go to the side display, where its
        // frontmost window is, so the main display's list can't offer it.
        let windows = [
            window(5, F.notes), window(3, F.chrome, on: F.sideDisplay), window(4, F.chrome), window(1, F.terminal),
        ]
        let rows = apps(windows, layout: both, focused: nil)
        #expect(rows.map(\.bundleID) == ["com.apple.Notes", "com.apple.Terminal"])
    }

    // MARK: Agreeing with tiling

    /// Front to back: Chrome on the side display, Terminal and Notes on the
    /// main one, then one more window of each, Chrome's on the main display
    /// and the others on the side display.
    static let twoDisplayDesktop: [WindowSnapshot] = [
        F.snapshot(3, F.chrome, at: F.cascadeFrame(3, on: F.sideDisplay)),
        F.snapshot(1, F.terminal, at: F.cascadeFrame(1, on: F.mainDisplay)),
        F.snapshot(5, F.notes, at: F.cascadeFrame(5, on: F.mainDisplay)),
        F.snapshot(4, F.chrome, at: F.cascadeFrame(4, on: F.mainDisplay)),
        F.snapshot(2, F.terminal, at: F.cascadeFrame(2, on: F.sideDisplay)),
        F.snapshot(6, F.notes, at: F.cascadeFrame(6, on: F.sideDisplay)),
    ]

    @Test(
        "Tiling any of the offered apps moves exactly the windows their rows count",
        arguments: [nil, 1, 2, 3] as [UInt32?], [[], ["com.apple.Notes"]] as [Set<String>])
    func agreesWithScopeResolver(focusedID: UInt32?, ignored: Set<String>) throws {
        let windows = Self.twoDisplayDesktop
        let focused = windows.first { $0.id.rawValue == focusedID }
        let rows = apps(windows, ignoring: ignored, layout: both, focused: focused)
        #expect(!rows.isEmpty)
        // The display the picker lists: the rule applied to every window on offer.
        let listed = TargetDisplayRule(layout: both, focusedWindowFrame: focused?.frame).targetDisplay(
            for: windows.filter { $0.app.bundleID.map { !ignored.contains($0) } ?? false })

        let config = RutaConfig(ignoredBundleIDs: Array(ignored))
        for picked in subsets(of: rows) where !picked.isEmpty {
            let bundleIDs = Set(picked.map(\.bundleID))
            // The dispatcher reads only the picked apps' windows.
            let context = WindowContext(
                frontmostApp: focused?.app, focusedWindow: focused,
                eligibleWindows: windows.filter { $0.app.bundleID.map(bundleIDs.contains) ?? false },
                layout: both)
            let target = try ScopeResolver(config: config).resolve(
                .apps(bundleIDs: picked.map(\.bundleID)), in: context, marked: [])
            #expect(target.display == listed)
            #expect(target.windows.count == picked.map(\.windowCount).reduce(0, +))
        }
    }

    /// Every subset of `rows`, each in `rows` order.
    func subsets(of rows: [PickableApp]) -> [[PickableApp]] {
        rows.reduce([[]]) { subsets, row in subsets + subsets.map { $0 + [row] } }
    }

    // MARK: Offered windows

    @Test("Only windows of apps with a bundle identifier that aren't ignored are offered")
    func offeredSkipsIgnoredAndBareApps() {
        let windows = [window(1, F.terminal), window(2, Self.bareTool), window(3, F.chrome)]
        let offered = PickableApp.offered(windows, ignoring: [F.chrome.bundleID ?? ""])
        #expect(offered.map(\.id) == [WindowID(rawValue: 1)])
    }

    @Test("Without a focused window, the offered windows decide the display the picker moves to")
    func offeredWindowsDecideTheDisplay() {
        let windows = [window(1, F.chrome, on: F.sideDisplay), window(2, F.terminal)]
        let rule = TargetDisplayRule(layout: both, focusedWindowFrame: nil)
        let display = rule.targetDisplay(for: PickableApp.offered(windows, ignoring: []))
        #expect(display?.id == F.sideDisplay.id)
        #expect(apps(windows, layout: both, focused: nil).map(\.bundleID) == [F.chrome.bundleID])
    }
}
