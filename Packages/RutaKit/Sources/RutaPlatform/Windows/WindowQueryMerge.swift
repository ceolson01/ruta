import RutaCore

/// What reading one app's windows produced.
enum ApplicationWindows: Hashable, Sendable {
    /// The app answered.
    ///
    /// - Parameter focusedWindowID: The app's focused window. Only read for
    ///   the frontmost app, whose focused window is the one the user is in.
    case read(RunningApplication, windows: [EligibleWindow], focusedWindowID: WindowID?)
    /// The app couldn't be read. The failure has already been logged.
    case failed(RunningApplication, AXFailure)
}

/// Combines the per-app results of a window query into one list.
enum WindowQueryMerge {
    /// The snapshots of every window that was read, front to back.
    ///
    /// - One app failing (hung, or quit mid-query) never fails the query:
    ///   its windows are left out and the rest are returned.
    /// - Losing Accessibility permission does fail it, because then every
    ///   app's windows are missing and an empty list would be a lie.
    /// - Windows are ordered by the window server's stacking order, frontmost
    ///   first, which is meaningful across apps; Accessibility's per-app
    ///   lists aren't.
    ///
    /// - Parameter stacking: The on-screen windows the query checked against.
    static func snapshots(
        from readings: [ApplicationWindows],
        stackedBy stacking: OnScreenWindows
    ) throws(WindowQueryError) -> [WindowSnapshot] {
        var snapshots: [WindowSnapshot] = []
        for reading in readings {
            switch reading {
            case .read(let app, let windows, let focusedWindowID):
                snapshots += windows.map { window in
                    WindowSnapshot(
                        id: window.id, app: app, title: window.title, frame: window.frame,
                        isFocused: window.id == focusedWindowID)
                }
            case .failed(_, .notTrusted):
                throw .accessibilityNotTrusted
            case .failed:
                continue
            }
        }
        // Every eligible window is on screen, so every window has an index;
        // the fallback only keeps the comparison total.
        func depth(_ snapshot: WindowSnapshot) -> Int { stacking.stackingIndex(of: snapshot.id) ?? .max }
        // Swift's sort is stable, so equal depths keep their relative order.
        return snapshots.sorted { depth($0) < depth($1) }
    }
}
