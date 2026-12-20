import E2ECheck
import Foundation

/// Drives Ruta Dev against a window host and checks where the windows end up.
///
/// The `ruta-e2e` command is a thin main over this, so tests can reach the
/// pieces it uses.
public enum E2E {
    private static let windowCount = 6
    private static let closedWindow = "E2E 3"

    /// Runs every scenario and returns the exit status: 0 when all passed, 1
    /// when one failed, 2 when the run couldn't start (Ruta Dev isn't
    /// running, or has no Accessibility).
    ///
    /// - Parameter arguments: `ruta-e2e --host <path to WindowHost.app>`.
    public static func run(arguments: [String]) async -> Int32 {
        guard let flag = arguments.firstIndex(of: "--host"), arguments.indices.contains(flag + 1) else {
            print("Usage: ruta-e2e --host <WindowHost.app>")
            return 2
        }
        return await run(hostApp: URL(filePath: arguments[flag + 1]))
    }

    private static func run(hostApp: URL) async -> Int32 {
        let watcher: DumpWatcher
        let ruta: RutaDev
        let baseline: Dump
        do {
            watcher = try DumpWatcher(fileURL: RutaDev.dumpFileURL)
            ruta = RutaDev(watcher: watcher)
            guard ruta.isRunning else {
                throw E2EError("Ruta Dev isn't running. Start it with make run, then run this again.")
            }
            baseline = try await ruta.dump()
            if let reason = Checks.preflight(baseline) { throw E2EError(reason) }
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
            try await scenarios(ruta: ruta, host: host, report: &report)
        } catch {
            report.recordError("run", "\(error)")
        }
        // Always, whatever happened above: leave no windows behind.
        await host.quit()
        await watcher.stop()
        return report.failures == 0 ? 0 : 1
    }

    private static func scenarios(ruta: RutaDev, host: HostApp, report: inout Report) async throws {
        try await host.waitUntilReady(windowCount: windowCount)
        try await host.activate()
        let start = try await ruta.dump()
        let hostWindows = start.windows(ownedBy: HostApp.bundleID)
        guard hostWindows.count == windowCount else {
            report.recordError(
                "launch",
                "Ruta sees \(hostWindows.count) of \(windowCount) host windows. Is Ruta Dev allowed Accessibility?")
            return
        }
        guard start.frontmostApp?.bundleID == HostApp.bundleID,
            let focused = hostWindows.first(where: { $0.id == start.focusedWindowID }),
            let display = start.display(containing: focused.frame)
        else {
            report.recordError("launch", "The host isn't in front, or Ruta can't see a focused host window.")
            return
        }
        let gaps = Gaps.load(from: RutaDev.configFileURL)
        let context = Checks.Context(hostBundleID: HostApp.bundleID, display: display, gaps: gaps)
        let original = Checks.hostFrames(in: start, ownedBy: HostApp.bundleID)
        report.record("launch", summary: "\(windowCount) host windows in front", problems: [])

        // Tile the host's six windows: a 2×3 grid.
        let sixWindows = Checks.GridExpectation(windowCount: windowCount, shape: .init(rows: 2, columns: 3), variant: 0)
        let tiled = try await ruta.run("tile-app")
        report.record(
            "tile-app", summary: "2×3 grid",
            problems: Checks.grid(tiled, expecting: sixWindows, in: context))
        let tiledFrames = Checks.hostFrames(in: tiled, ownedBy: HostApp.bundleID)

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
            problems: Checks.frames(undone, restoredTo: tiledFrames, after: "undo", hostBundleID: HostApp.bundleID))
        let undoneAgain = try await ruta.run("undo")
        report.record(
            "undo again", summary: "back to where the windows started",
            problems: Checks.frames(undoneAgain, restoredTo: original, after: "undo", hostBundleID: HostApp.bundleID))

        // Five windows: the focused one takes the leftover cell.
        try await host.closeWindow(titled: closedWindow)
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
    }
}
