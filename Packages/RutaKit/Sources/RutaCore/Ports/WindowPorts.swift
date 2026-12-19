// Ports: the protocols RutaFeatures depends on and RutaPlatform implements.
// RutaFeatures' tests implement them with in-memory fakes.

/// Reads windows and apps. Every call reads fresh state from the system.
public protocol WindowProviding: Sendable {
    /// The frontmost regular app, if any.
    func frontmostApplication() async -> RunningApplication?

    /// The focused window of the frontmost app, if it's eligible for layout.
    ///
    /// Nil when no regular app is in front, the app has no focused window,
    /// the window isn't eligible, or the app didn't answer.
    ///
    /// - Throws: ``WindowQueryError/accessibilityNotTrusted`` without any
    ///   Accessibility access, or ``WindowQueryError/accessDenied(_:)`` when
    ///   the frontmost app refuses Ruta's requests. The command the user just
    ///   gave is about that app, so the error names it rather than doing
    ///   nothing.
    func focusedWindow() async throws(WindowQueryError) -> WindowSnapshot?

    /// Eligible windows on the current Space, across all displays, front to
    /// back in the window server's stacking order (the frontmost window
    /// first, whichever app it belongs to).
    ///
    /// A window is eligible when it's a standard window (not a panel, sheet or
    /// popover), is on screen in the current Space, isn't minimized or full
    /// screen, its app isn't hidden, and it isn't one of Ruta's own windows.
    ///
    /// An app that can't be read is left out and the others are still
    /// returned: one that doesn't answer in time, quits during the query, or
    /// refuses Ruta's requests because the user allowed Accessibility only
    /// for some apps.
    ///
    /// Apps the user chose to ignore are *not* filtered here: that's a policy,
    /// so RutaFeatures applies it from the config.
    ///
    /// - Parameter pids: Only include windows of these processes; nil for all
    ///   regular apps.
    /// - Throws: ``WindowQueryError/accessibilityNotTrusted`` without any
    ///   Accessibility access.
    func eligibleWindows(ownedBy pids: Set<ProcessID>?) async throws(WindowQueryError) -> [WindowSnapshot]

    /// Every running regular app, for the app picker and group editor.
    func runningApplications() async -> [RunningApplication]
}

/// Why windows couldn't be read.
public enum WindowQueryError: Error, Hashable, Sendable {
    /// Ruta has no Accessibility access at all, for any app.
    case accessibilityNotTrusted
    /// Accessibility is allowed for some apps but this app refuses Ruta's
    /// requests.
    case accessDenied(RunningApplication)
}

/// Moves and resizes windows.
public protocol WindowMoving: Sendable {
    /// Moves every window in `plan` and reports where each one ended up.
    ///
    /// A window whose app won't take the exact size (terminals resize in whole
    /// character cells) is centered inside its target frame.
    ///
    /// Failures are per window: one app that doesn't answer, or refuses
    /// Ruta's requests, fails only its own windows. Without any Accessibility
    /// access, every window fails with ``WindowMoveFailure/notPermitted``.
    func apply(_ plan: LayoutPlan) async -> ApplyReport
}

/// Reads the display arrangement.
public protocol ScreenProviding: Sendable {
    /// Every connected display, read fresh, in global display coordinates.
    func currentLayout() async -> ScreenLayout
}
