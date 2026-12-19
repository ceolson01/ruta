import AppKit
import Foundation
import RutaCore

/// The running apps and which one is frontmost, as AppKit reports them at
/// one moment, with Ruta itself already left out.
///
/// AppKit updates `NSRunningApplication` on the main thread, so Ruta reads
/// it there (``current(excluding:)``) and copies what it needs into this
/// `Sendable` value. The value then crosses to the AX actor, where the
/// Accessibility work happens. Everything else here is pure selection logic.
struct WorkspaceSnapshot: Hashable, Sendable {
    /// One running app and the AppKit state that decides whether Ruta uses it.
    struct Application: Hashable, Sendable {
        let app: RunningApplication
        /// The app has a Dock icon (`activationPolicy == .regular`). Menu bar
        /// extras and background agents aren't regular and have no windows
        /// worth tiling.
        let isRegular: Bool
        /// The user hid the app (⌘H). Its windows are invisible.
        let isHidden: Bool
    }

    /// In AppKit's order.
    let applications: [Application]
    /// The frontmost app's process, or nil when nothing or Ruta itself is in
    /// front. It can name an app that isn't regular; ``frontmostApplication``
    /// checks that.
    let frontmostPID: ProcessID?

    /// - Parameter ownPID: Ruta's own process. It's dropped here, at the
    ///   source, so no query can ever return or move one of Ruta's windows.
    init(applications: [Application], frontmostPID: ProcessID?, excluding ownPID: ProcessID) {
        self.applications = applications.filter { $0.app.pid != ownPID }
        self.frontmostPID = frontmostPID == ownPID ? nil : frontmostPID
    }
}

// MARK: - Selection

extension WorkspaceSnapshot {
    /// The frontmost app, if it's a regular app.
    ///
    /// Nil while Ruta's own Settings window is in front: no other app's
    /// window has focus then.
    var frontmostApplication: RunningApplication? {
        applications.first { $0.app.pid == frontmostPID && $0.isRegular }?.app
    }

    /// Every regular app, hidden or not, sorted by name the way Finder sorts.
    var regularApplications: [RunningApplication] {
        applications.filter(\.isRegular).map(\.app).sorted(by: Self.nameOrder)
    }

    /// The apps whose windows may be laid out: regular and not hidden,
    /// optionally limited to `pids`, in AppKit's order.
    func layoutCandidates(limitedTo pids: Set<ProcessID>?) -> [RunningApplication] {
        applications
            .filter { $0.isRegular && !$0.isHidden && (pids?.contains($0.app.pid) ?? true) }
            .map(\.app)
    }

    /// Finder's name order ("App 2" before "App 10"), then process ID so two
    /// copies of the same app always come out in the same order.
    private static func nameOrder(_ lhs: RunningApplication, _ rhs: RunningApplication) -> Bool {
        switch lhs.name.localizedStandardCompare(rhs.name) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: lhs.pid < rhs.pid
        }
    }
}

// MARK: - Reading from AppKit

extension WorkspaceSnapshot {
    /// Reads the running apps from `NSWorkspace`.
    @MainActor
    static func current(excluding ownPID: ProcessID) -> WorkspaceSnapshot {
        let workspace = NSWorkspace.shared
        return WorkspaceSnapshot(
            applications: workspace.runningApplications
                .filter { !$0.isTerminated }
                .map(Application.init),
            frontmostPID: workspace.frontmostApplication?.processIdentifier,
            excluding: ownPID
        )
    }
}

extension WorkspaceSnapshot.Application {
    @MainActor
    init(_ running: NSRunningApplication) {
        self.init(
            app: RunningApplication(
                pid: running.processIdentifier,
                bundleID: running.bundleIdentifier,
                name: Self.displayName(
                    localizedName: running.localizedName, bundleID: running.bundleIdentifier,
                    pid: running.processIdentifier)
            ),
            isRegular: running.activationPolicy == .regular,
            isHidden: running.isHidden
        )
    }

    /// The name to show for an app. `localizedName` is missing only for
    /// unusual processes, such as a bare executable; fall back to something
    /// that still identifies it.
    static func displayName(localizedName: String?, bundleID: String?, pid: ProcessID) -> String {
        if let localizedName, !localizedName.isEmpty { return localizedName }
        return bundleID ?? "Process \(pid)"
    }
}
