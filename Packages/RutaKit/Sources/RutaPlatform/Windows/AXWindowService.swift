import ApplicationServices
import Foundation
import RutaCore

/// Reads and moves other apps' windows: the Accessibility adapter for
/// ``WindowProviding`` and ``WindowMoving``.
///
/// ## Isolation
///
/// The service is an immutable `Sendable` value with no state of its own,
/// so it can be shared freely.
/// Each call does its work in two places:
///
/// - **Main actor:** reading `NSWorkspace` and `NSRunningApplication`, which
///   AppKit updates on the main thread. These reads are quick and local.
///   They're copied into a ``WorkspaceSnapshot`` that can cross actors.
/// - **``AXActor``:** every Accessibility call, because each one is blocking
///   IPC to another app. Running them on the AX thread keeps the main thread
///   (and so Ruta's menu) responsive even when an app hangs.
///
/// ## Hung apps
///
/// A call to an app that doesn't answer gives up after the process-wide
/// messaging timeout (``AXElement/defaultMessagingTimeout``). The service
/// doesn't set it: the app sets it once at launch with
/// ``AXElement/configureGlobalMessagingTimeout(_:)``, because a timeout set
/// on an app element would cover only that element object, not the windows
/// read through it.
///
/// ## Freshness
///
/// Nothing is cached between calls. Each call reads the system again, since
/// windows open, close and move between commands, and Accessibility is the
/// source of truth.
///
/// ## Ruta's own windows
///
/// Ruta's process is left out of everything: queries never return its
/// windows and plans never move them.
public struct AXWindowService: WindowProviding, WindowMoving {
    private let ownPID: ProcessID
    private let reader: AXWindowReader
    private let mover: AXWindowMover

    /// Creates the service for the current process.
    public init() {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        self.ownPID = ownPID
        reader = AXWindowReader()
        mover = AXWindowMover(ownPID: ownPID)
    }

    // MARK: WindowProviding

    /// The frontmost regular app, or nil when Ruta itself is in front.
    public func frontmostApplication() async -> RunningApplication? {
        await WorkspaceSnapshot.current(excluding: ownPID).frontmostApplication
    }

    /// The frontmost app's focused window, if it's eligible for layout.
    public func focusedWindow() async throws(WindowQueryError) -> WindowSnapshot? {
        try requireTrust()
        guard let app = await WorkspaceSnapshot.current(excluding: ownPID).frontmostApplication else {
            return nil
        }
        return try await reader.focusedWindow(of: app)
    }

    /// Eligible windows on the current Space, front to back.
    ///
    /// An app that doesn't answer in time, or quits mid-query, is logged and
    /// left out; the other apps' windows are still returned.
    public func eligibleWindows(ownedBy pids: Set<ProcessID>?) async throws(WindowQueryError) -> [WindowSnapshot] {
        try requireTrust()
        let workspace = await WorkspaceSnapshot.current(excluding: ownPID)
        let apps = workspace.layoutCandidates(limitedTo: pids)
        guard !apps.isEmpty else { return [] }
        return try await reader.eligibleWindows(of: apps, frontmostPID: workspace.frontmostPID)
    }

    /// Every running regular app except Ruta, sorted by name.
    public func runningApplications() async -> [RunningApplication] {
        await WorkspaceSnapshot.current(excluding: ownPID).regularApplications
    }

    // MARK: WindowMoving

    /// Moves every window in `plan` and reports where each one ended up.
    ///
    /// Without Accessibility permission every window fails with
    /// ``WindowMoveFailure/notPermitted``, rather than the misleading
    /// "window gone" that failed lookups would otherwise produce.
    public func apply(_ plan: LayoutPlan) async -> ApplyReport {
        guard !plan.isEmpty else { return ApplyReport() }
        guard AXIsProcessTrusted() else { return ApplyReport(failing: plan, with: .notPermitted) }
        return await mover.apply(plan)
    }

    // MARK: Permission

    /// Throws when Ruta lacks Accessibility permission.
    ///
    /// Checked up front because without permission every app read fails, and
    /// the query would otherwise look like "no windows" instead of "not allowed".
    private func requireTrust() throws(WindowQueryError) {
        guard AXIsProcessTrusted() else { throw .accessibilityNotTrusted }
    }
}
