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

    func window(_ id: UInt32, _ app: RunningApplication) -> WindowSnapshot {
        F.snapshot(id, app)
    }

    func apps(_ windows: [WindowSnapshot], ignoring ignored: Set<String> = []) -> [PickableApp] {
        PickableApp.apps(owning: windows, ignoring: ignored)
    }

    // MARK: Rows

    @Test("One row per app, in the order of each app's frontmost window, counting its windows")
    func rowsInFrontToBackOrder() {
        let windows = [
            window(1, F.terminal), window(3, F.chrome), window(2, F.terminal), window(5, F.notes),
            window(4, F.chrome),
        ]
        #expect(
            apps(windows) == [
                PickableApp(bundleID: "com.apple.Terminal", name: "Terminal", windowCount: 2),
                PickableApp(bundleID: "com.google.Chrome", name: "Chrome", windowCount: 2),
                PickableApp(bundleID: "com.apple.Notes", name: "Notes", windowCount: 1),
            ])
    }

    @Test("Two processes of one app are one row, since tiling matches by bundle identifier")
    func processesGroupedByBundleID() {
        let windows = [window(1, F.terminal), window(2, Self.otherTerminal), window(3, F.notes)]
        let rows = apps(windows)
        #expect(rows.map(\.bundleID) == ["com.apple.Terminal", "com.apple.Notes"])
        #expect(rows.first?.windowCount == 2)
    }

    @Test("Apps without a bundle identifier are left out")
    func noBundleID() {
        let windows = [window(1, Self.bareTool), window(2, F.notes)]
        #expect(apps(windows).map(\.bundleID) == ["com.apple.Notes"])
    }

    @Test("Ignored apps are left out")
    func ignoredApps() {
        let windows = [window(1, F.terminal), window(2, F.chrome), window(3, F.notes)]
        let rows = apps(windows, ignoring: ["com.google.Chrome"])
        #expect(rows.map(\.bundleID) == ["com.apple.Terminal", "com.apple.Notes"])
    }

    @Test("No windows: no rows")
    func nothingToOffer() {
        #expect(apps([]).isEmpty)
    }
}
