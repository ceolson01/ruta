import CoreGraphics
import Foundation
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Scope resolver")
struct ScopeResolverTests {
    typealias F = Fixtures

    /// Two Terminal windows (1 focused, 2), two Chrome windows (3, 4) and one
    /// Notes window (5), front to back, all on the main display.
    let windows = [
        F.snapshot(1, F.terminal, focused: true), F.snapshot(3, F.chrome), F.snapshot(2, F.terminal),
        F.snapshot(5, F.notes), F.snapshot(4, F.chrome),
    ]

    func context(
        _ windows: [WindowSnapshot]? = nil, frontmost: RunningApplication? = F.terminal, focused: UInt32? = 1,
        displays: [Display] = [F.mainDisplay]
    ) -> WindowContext {
        let windows = windows ?? self.windows
        return WindowContext(
            frontmostApp: frontmost, focusedWindow: windows.first { $0.id.rawValue == focused },
            eligibleWindows: windows, layout: ScreenLayout(displays: displays))
    }

    func resolve(
        _ scope: TileScope, config: RutaConfig = .default, in context: WindowContext? = nil, marked: [UInt32] = []
    ) throws(NothingToDoReason) -> TileTarget {
        try ScopeResolver(config: config).resolve(
            scope, in: context ?? self.context(), marked: marked.map { WindowID(rawValue: $0) })
    }

    func ids(_ target: TileTarget) -> [UInt32] {
        target.windows.map(\.id.rawValue)
    }

    // MARK: Scopes

    @Test("Frontmost app: that app's windows only")
    func frontmostApp() throws {
        let target = try resolve(.frontmostApp)
        #expect(ids(target) == [1, 2])
        #expect(target.appOrder.isEmpty)
    }

    @Test("Frontmost app with no app in front: nothing to tile")
    func noFrontmostApp() {
        #expect(throws: NothingToDoReason.noFrontmostApp) {
            try resolve(.frontmostApp, in: context(frontmost: nil, focused: nil))
        }
    }

    @Test("All visible: every window, front to back")
    func allVisible() throws {
        #expect(ids(try resolve(.allVisible)) == [1, 3, 2, 5, 4])
    }

    @Test("A group: its apps' windows, filling the grid in the group's app order")
    func group() throws {
        let group = AppGroup(
            name: "Writing",
            apps: [
                AppIdentity(bundleID: "com.apple.Notes", name: "Notes"),
                AppIdentity(bundleID: "com.google.Chrome", name: "Chrome"),
            ])
        let target = try resolve(.group(group.id), config: RutaConfig(groups: [group]))
        #expect(ids(target) == [3, 5, 4])
        #expect(target.appOrder == ["com.apple.Notes", "com.google.Chrome"])
    }

    @Test("An unknown group has nothing to tile")
    func unknownGroup() {
        let id = UUID()
        #expect(throws: NothingToDoReason.unknownGroup(id)) {
            try resolve(.group(id))
        }
    }

    @Test("Picked apps: their windows, in the order picked")
    func pickedApps() throws {
        let target = try resolve(.apps(bundleIDs: ["com.apple.Notes", "com.apple.Terminal"]))
        #expect(ids(target) == [1, 2, 5])
        #expect(target.appOrder == ["com.apple.Notes", "com.apple.Terminal"])
    }

    @Test("Marked: still-eligible marked windows in mark order, apps ordered by first mark")
    func marked() throws {
        let target = try resolve(.marked, marked: [4, 99, 2, 3])
        #expect(ids(target) == [4, 2, 3])
        #expect(target.appOrder == ["com.google.Chrome", "com.apple.Terminal"])
    }

    @Test("Marked with nothing marked: nothing to tile")
    func noMarks() {
        #expect(throws: NothingToDoReason.noMarkedWindows) {
            try resolve(.marked)
        }
    }

    @Test("Marked windows that all closed: nothing to tile")
    func marksAllGone() {
        #expect(throws: NothingToDoReason.noWindowsInScope) {
            try resolve(.marked, marked: [98, 99])
        }
    }

    // MARK: Ignored apps

    @Test(
        "Ignored apps are left out of every scope",
        arguments: [TileScope.allVisible, .marked, .apps(bundleIDs: ["com.google.Chrome", "com.apple.Notes"])])
    func ignored(scope: TileScope) throws {
        let config = RutaConfig(ignoredBundleIDs: ["com.google.Chrome"])
        let target = try resolve(scope, config: config, marked: [3, 5, 4])
        #expect(!target.windows.contains { $0.app == F.chrome })
        #expect(target.windows.contains { $0.app == F.notes })
    }

    @Test("An ignored frontmost app: the command is about that app, so it's named")
    func ignoredFrontmostApp() {
        let config = RutaConfig(ignoredBundleIDs: ["com.apple.Terminal"])
        #expect(throws: NothingToDoReason.ignoredApp("com.apple.Terminal")) {
            try resolve(.frontmostApp, config: config)
        }
    }

    @Test("Picked apps that are all ignored have nothing to tile")
    func onlyIgnored() {
        let config = RutaConfig(ignoredBundleIDs: ["com.apple.Terminal"])
        #expect(throws: NothingToDoReason.noWindowsInScope) {
            try resolve(.apps(bundleIDs: ["com.apple.Terminal"]), config: config)
        }
    }

    // MARK: Named apps

    @Test("A group and picked apps name their apps; the other scopes don't")
    func namedApps() {
        let group = AppGroup(
            name: "Writing",
            apps: [
                AppIdentity(bundleID: "com.apple.Notes", name: "Notes"),
                AppIdentity(bundleID: "com.google.Chrome", name: "Chrome"),
            ])
        let resolver = ScopeResolver(config: RutaConfig(groups: [group]))
        #expect(resolver.namedApps(of: .group(group.id)) == ["com.apple.Notes", "com.google.Chrome"])
        #expect(resolver.namedApps(of: .apps(bundleIDs: ["com.apple.Terminal"])) == ["com.apple.Terminal"])
        #expect(resolver.namedApps(of: .group(UUID())) == nil)
        for scope in [TileScope.frontmostApp, .allVisible, .marked] {
            #expect(resolver.namedApps(of: scope) == nil)
        }
    }

    // MARK: Target display

    /// Terminal windows 1–2 on the main display and 3–4 on the side display.
    var twoDisplayWindows: [WindowSnapshot] {
        [
            F.snapshot(1, at: F.cascadeFrame(1, on: F.mainDisplay)),
            F.snapshot(3, at: F.cascadeFrame(3, on: F.sideDisplay)),
            F.snapshot(2, at: F.cascadeFrame(2, on: F.mainDisplay)),
            F.snapshot(4, at: F.cascadeFrame(4, on: F.sideDisplay)),
        ]
    }

    @Test("The focused window's display is the target; windows on the other display stay")
    func focusedDisplay() throws {
        let both = [F.mainDisplay, F.sideDisplay]
        let onSide = try resolve(.allVisible, in: context(twoDisplayWindows, focused: 3, displays: both))
        #expect(onSide.display == F.sideDisplay)
        #expect(ids(onSide) == [3, 4])

        let onMain = try resolve(.allVisible, in: context(twoDisplayWindows, focused: 2, displays: both))
        #expect(onMain.display == F.mainDisplay)
        #expect(ids(onMain) == [1, 2])
    }

    @Test("The focused window decides even when it isn't in the scope")
    func focusedOutsideScope() throws {
        let both = [F.mainDisplay, F.sideDisplay]
        let windows = twoDisplayWindows + [F.snapshot(9, F.notes, at: F.cascadeFrame(9, on: F.mainDisplay))]
        let target = try resolve(
            .allVisible, config: RutaConfig(ignoredBundleIDs: ["com.apple.Notes"]),
            in: context(windows, frontmost: F.notes, focused: 9, displays: both))
        #expect(target.display == F.mainDisplay)
        #expect(ids(target) == [1, 2])
    }

    @Test("Without a focused window, the frontmost window in the scope decides")
    func frontmostWindowDisplay() throws {
        let both = [F.mainDisplay, F.sideDisplay]
        let target = try resolve(.allVisible, in: context(twoDisplayWindows, focused: nil, displays: both))
        #expect(target.display == F.mainDisplay)

        let marked = try resolve(
            .marked, in: context(twoDisplayWindows, focused: nil, displays: both), marked: [2, 4, 3])
        // Window 3 is in front of 2 and 4, so its display wins over mark order.
        #expect(marked.display == F.sideDisplay)
        #expect(ids(marked) == [4, 3])
    }

    @Test("A window mostly on the target display counts, one mostly off it doesn't")
    func mostlyOnDisplay() throws {
        let both = [F.mainDisplay, F.sideDisplay]
        let straddling = [
            F.snapshot(1, at: CGRect(x: 1500, y: 100, width: 600, height: 400), focused: true),  // 420 pt on main
            F.snapshot(2, at: CGRect(x: 1800, y: 100, width: 600, height: 400)),  // 480 pt on side
        ]
        let target = try resolve(.allVisible, in: context(straddling, focused: 1, displays: both))
        #expect(target.display == F.mainDisplay)
        #expect(ids(target) == [1])
    }

    // MARK: Area

    @Test("The area is the visible frame minus the screen-edge gaps")
    func area() throws {
        let gaps = GapOptions(inner: 4, screenEdge: EdgeInsets(top: 10, left: 20, bottom: 30, right: 40))
        let target = try resolve(.allVisible, config: RutaConfig(gaps: gaps))
        #expect(target.area == CGRect(x: 20, y: 35, width: 1860, height: 1015))
    }

    @Test("Gaps that leave no room: nothing to tile")
    func noUsableArea() {
        let tiny = Display(
            id: DisplayID(rawValue: 7), name: "Tiny", frame: CGRect(x: 0, y: 0, width: 300, height: 300),
            visibleFrame: CGRect(x: 0, y: 0, width: 300, height: 300), isPrimary: true)
        let windows = [F.snapshot(1, at: CGRect(x: 10, y: 10, width: 100, height: 100), focused: true)]
        let config = RutaConfig(gaps: GapOptions(inner: 8, screenEdge: EdgeInsets(all: 200)))
        #expect(throws: NothingToDoReason.noUsableArea) {
            try resolve(.allVisible, config: config, in: context(windows, displays: [tiny]))
        }
    }

    @Test("No displays: nothing to tile")
    func noDisplays() {
        #expect(throws: NothingToDoReason.noDisplays) {
            try resolve(.allVisible, in: context(displays: []))
        }
    }

    @Test("No windows at all: nothing to tile")
    func noWindows() {
        #expect(throws: NothingToDoReason.noWindowsInScope) {
            try resolve(.allVisible, in: context([], focused: nil))
        }
    }
}
