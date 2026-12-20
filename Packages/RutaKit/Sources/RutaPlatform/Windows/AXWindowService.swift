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
/// messaging timeout (``AXElement/messagingTimeout``). The service doesn't
/// set it: ``AXActor`` does when its thread starts, because a timeout set on
/// an app element would cover only that element object, not the windows
/// read through it.
///
/// ## Accessibility access
///
/// Since macOS 27.3 the user can allow Accessibility for some apps only, and
/// each app then accepts or refuses Ruta's requests on its own. So only *no*
/// access at all fails a whole call, and it's checked up front. Otherwise an
/// app that refuses is handled like one that doesn't answer: its windows are
/// skipped, or fail to move, and the rest go ahead. The exception is the
/// focused window, which throws ``WindowQueryError/accessDenied(_:)`` naming
/// the app, because the user's command is about that one window.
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
    private let trustAPI: AccessibilityTrustAPI
    private let reader: AXWindowReader
    private let mover: AXWindowMover

    /// Creates the service for the current process, checking the system's
    /// real Accessibility access.
    public init() {
        self.init(trustAPI: .system)
    }

    /// Creates the service with the access check it should use, so tests
    /// can fake the access level.
    init(trustAPI: AccessibilityTrustAPI) {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        self.ownPID = ownPID
        self.trustAPI = trustAPI
        reader = AXWindowReader()
        mover = AXWindowMover(ownPID: ownPID)
    }

    // MARK: WindowProviding

    /// The frontmost regular app, or nil when Ruta itself is in front.
    public func frontmostApplication() async -> RunningApplication? {
        await WorkspaceSnapshot.current(excluding: ownPID).frontmostApplication
    }

    /// The frontmost app's focused window, if it's eligible for layout.
    ///
    /// - Throws: ``WindowQueryError/accessibilityNotTrusted`` without any
    ///   access, or ``WindowQueryError/accessDenied(_:)`` when the frontmost
    ///   app refuses Ruta.
    public func focusedWindow() async throws(WindowQueryError) -> WindowSnapshot? {
        try requireAccess()
        guard let app = await WorkspaceSnapshot.current(excluding: ownPID).frontmostApplication else {
            return nil
        }
        return try await reader.focusedWindow(of: app).focusedWindow()
    }

    /// Eligible windows on the current Space, front to back by the window
    /// server's stacking order.
    ///
    /// An app that doesn't answer in time, quits mid-query, or refuses Ruta's
    /// requests is logged and left out; the other apps' windows are still
    /// returned.
    ///
    /// - Throws: ``WindowQueryError/accessibilityNotTrusted`` without any access.
    public func eligibleWindows(ownedBy pids: Set<ProcessID>?) async throws(WindowQueryError) -> [WindowSnapshot] {
        try requireAccess()
        let workspace = await WorkspaceSnapshot.current(excluding: ownPID)
        let apps = workspace.layoutCandidates(limitedTo: pids)
        guard !apps.isEmpty else { return [] }
        return await reader.eligibleWindows(of: apps, frontmostPID: workspace.frontmostPID)
    }

    /// Every running regular app except Ruta, sorted by name.
    public func runningApplications() async -> [RunningApplication] {
        await WorkspaceSnapshot.current(excluding: ownPID).applicationsByName
    }

    // MARK: Diagnostics

    /// What ``eligibleWindows(ownedBy:)`` with no limit returns, from the
    /// same read, plus every window and app it left out, with why. For the
    /// debug dump only.
    ///
    /// Not part of ``WindowProviding``: it describes this adapter's
    /// Accessibility reading, which no use case needs, so only the debug
    /// dump, which holds the concrete service, can ask.
    ///
    /// - Throws: ``WindowQueryError/accessibilityNotTrusted`` without any access.
    public func surveyWindows() async throws(WindowQueryError) -> WindowSurvey {
        try requireAccess()
        let workspace = await WorkspaceSnapshot.current(excluding: ownPID)
        return await reader.survey(
            of: workspace.layoutCandidates(limitedTo: nil), hidden: workspace.hiddenApplications,
            frontmostPID: workspace.frontmostPID)
    }

    // MARK: WindowMoving

    /// Moves every window in `plan` and reports where each one ended up.
    ///
    /// Without any Accessibility access every window fails with
    /// ``WindowMoveFailure/notPermitted``, rather than the misleading
    /// "window gone" that failed lookups would otherwise produce. With access
    /// for some apps only, the windows of an app that refuses Ruta fail with
    /// `notPermitted` and the others still move.
    public func apply(_ plan: LayoutPlan) async -> ApplyReport {
        guard !plan.isEmpty else { return ApplyReport() }
        guard trustAPI.access().isGranted else { return ApplyReport(failing: plan, with: .notPermitted) }
        return await mover.apply(plan)
    }

    // MARK: Access

    /// Throws when Ruta has no Accessibility access at all.
    ///
    /// Checked up front because then every app read fails, and the query
    /// would otherwise look like "no windows" instead of "not allowed". With
    /// access for some apps, the apps themselves decide, one by one.
    private func requireAccess() throws(WindowQueryError) {
        guard trustAPI.access().isGranted else { throw .accessibilityNotTrusted }
    }
}
