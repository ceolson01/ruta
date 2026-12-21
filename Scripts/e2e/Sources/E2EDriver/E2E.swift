import E2ECheck
import Foundation

/// Drives Ruta Dev against a window host and checks where the windows end up.
///
/// The `ruta-e2e` command is a thin main over this, so tests can reach the
/// pieces it uses.
public enum E2E {
    private static let windowCount = 6
    private static let closedWindow = 3
    private static let secondWindowCount = 3

    /// Runs every scenario and returns the exit status: 0 when all passed, 1
    /// when one failed, 2 when the run couldn't start (the screen is locked,
    /// Ruta Dev isn't running, has no Accessibility, or has Tiling settings
    /// the checks don't expect).
    ///
    /// - Parameter arguments: `ruta-e2e --host <WindowHost.app> --host2 <the
    ///   second copy>`: the same host program wrapped under another bundle ID.
    public static func run(arguments: [String]) async -> Int32 {
        func value(after flag: String) -> URL? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
            return URL(filePath: arguments[index + 1])
        }
        guard let first = value(after: "--host"), let second = value(after: "--host2") else {
            print("Usage: ruta-e2e --host <WindowHost.app> --host2 <WindowHost2.app>")
            return 2
        }
        return await run(hostApp: first, secondHostApp: second)
    }

    private static func run(hostApp: URL, secondHostApp: URL) async -> Int32 {
        let watcher: DumpWatcher
        let ruta: RutaDev
        let baseline: Dump
        do {
            watcher = try DumpWatcher(fileURL: RutaDev.dumpFileURL)
            ruta = RutaDev(watcher: watcher)
            guard !ConsoleSession.isScreenLocked else {
                throw E2EError("The screen is locked. Unlock it, then run this again.")
            }
            guard ruta.isRunning else {
                throw E2EError("Ruta Dev isn't running. Start it with make run, then run this again.")
            }
            baseline = try await ruta.dump()
            let grid = GridSettings.load(from: RutaDev.configFileURL)
            if let reason = Checks.preflight(baseline, grid: grid) { throw E2EError(reason) }
        } catch {
            print("Can't run: \(error)")
            return 2
        }

        var report = Report()
        let host: HostApp
        do {
            host = try HostApp(appURL: hostApp, windowCount: windowCount)
        } catch {
            print("Can't run: the host didn't start: \(error)")
            await watcher.stop()
            return 2
        }

        do {
            try await scenarios(ruta: ruta, host: host, secondHostApp: secondHostApp, report: &report)
        } catch {
            report.recordError("run", "\(error)")
        }
        // Always, whatever happened above: leave no windows behind.
        await host.quit()
        await watcher.stop()
        return report.failures == 0 ? 0 : 1
    }

    private static func scenarios(
        ruta: RutaDev, host: HostApp, secondHostApp: URL, report: inout Report
    ) async throws {
        try await host.waitUntilReady(windowCount: windowCount)
        try await host.activate()
        let start = try await ruta.dump()
        let hostWindows = start.windows(ownedBy: host.bundleID)
        guard hostWindows.count == windowCount else {
            report.recordError(
                "launch",
                "Ruta sees \(hostWindows.count) of \(windowCount) host windows. Is Ruta Dev allowed Accessibility?")
            return
        }
        guard start.frontmostApp?.bundleID == host.bundleID,
            let focused = hostWindows.first(where: { $0.id == start.focusedWindowID }),
            let display = start.display(containing: focused.frame)
        else {
            report.recordError("launch", "The host isn't in front, or Ruta can't see a focused host window.")
            return
        }
        let gaps = Gaps.load(from: RutaDev.configFileURL)
        let context = Checks.Context(hostBundleID: host.bundleID, display: display, gaps: gaps)
        let original = Checks.hostFrames(in: start, ownedBy: host.bundleID)
        report.record("launch", summary: "\(windowCount) host windows in front", problems: [])

        // Tile the host's six windows: a 2×3 grid.
        let sixWindows = Checks.GridExpectation(windowCount: windowCount, shape: .init(rows: 2, columns: 3), variant: 0)
        let tiled = try await ruta.run("tile-app")
        report.record(
            "tile-app", summary: "2×3 grid",
            problems: Checks.grid(tiled, expecting: sixWindows, in: context))
        let tiledFrames = Checks.hostFrames(in: tiled, ownedBy: host.bundleID)

        // Again: the shape cycles.
        let cycled = try await ruta.run("tile-app")
        let cycle = Checks.GridExpectation(
            windowCount: windowCount, differsFrom: tiled.lastLayout?.shape, variant: 1)
        report.record(
            "tile-app again", summary: "shape changed to \(cycled.lastLayout?.shape?.description ?? "?")",
            problems: Checks.grid(cycled, expecting: cycle, in: context))

        // Undo is a stack: the first step back is the 2×3 layout, the second the start.
        let undone = try await ruta.run("undo")
        report.record(
            "undo", summary: "back to the 2×3 grid",
            problems: Checks.frames(undone, restoredTo: tiledFrames, after: "undo", hostBundleID: host.bundleID))
        let undoneAgain = try await ruta.run("undo")
        report.record(
            "undo again", summary: "back to where the windows started",
            problems: Checks.frames(undoneAgain, restoredTo: original, after: "undo", hostBundleID: host.bundleID))

        // Five windows: the focused one takes the leftover cell.
        try await host.closeWindow(number: closedWindow)
        let five = try await ruta.run("tile-app")
        let fiveWindows = Checks.GridExpectation(
            windowCount: windowCount - 1, shape: .init(rows: 2, columns: 3), variant: 0)
        report.record(
            "tile-app, 5 windows", summary: "focused window has the larger slot",
            problems: Checks.grid(five, expecting: fiveWindows, in: context))

        // A snap: the focused window takes the left half.
        let snapped = try await ruta.run("snap-left-half")
        report.record(
            "snap-left-half", summary: "focused window in the left half",
            problems: Checks.leftHalf(snapped, in: context))

        // Two apps at once. This is the only place tiling across apps runs on
        // a real desktop, and it moves nothing of the user's: `tile-apps`
        // names exactly the two hosts. (`tile-all` would take every window on
        // the desktop, so it has no scenario here: the app's own unit
        // tests cover its scope and ordering.)
        let second = try HostApp(
            appURL: secondHostApp, bundleID: HostApp.secondBundleID, titlePrefix: "E2E B",
            windowCount: secondWindowCount)
        do {
            try await mixedApps(ruta: ruta, host: host, second: second, context: context, report: &report)
        } catch {
            await second.quit()
            throw error
        }
        await second.quit()
    }

    /// Starts the second host, gives focus back to the first, and tiles both.
    private static func mixedApps(
        ruta: RutaDev, host: HostApp, second: HostApp, context: Checks.Context, report: inout Report
    ) async throws {
        try await second.waitUntilReady(windowCount: secondWindowCount)
        // The second host took the front on launch; the first has to be
        // frontmost for its focused window to take the first slot.
        try await host.activate()
        let apps = [host.bundleID, second.bundleID]
        let mixed = try await ruta.run("tile-apps", parameters: ["apps": apps.joined(separator: ",")])
        let expectation = Checks.GridExpectation(
            command: "tile-apps", windowCount: windowCount - 1 + secondWindowCount, variant: 0)
        report.record(
            "tile-apps, two apps", summary: "one grid, grouped by app",
            problems: Checks.groupedGrid(mixed, apps: apps, expecting: expectation, in: context))
    }
}
