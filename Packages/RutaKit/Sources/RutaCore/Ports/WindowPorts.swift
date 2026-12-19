// Ports: the protocols RutaFeatures depends on and RutaPlatform implements.
// RutaFeatures' tests implement them with in-memory fakes.

/// Reads windows and apps. Every call reads fresh state from the system.
public protocol WindowProviding: Sendable {
    /// The frontmost regular app, if any.
    func frontmostApplication() async -> RunningApplication?

    /// The focused window of the frontmost app, if it's eligible for layout.
    func focusedWindow() async throws(WindowQueryError) -> WindowSnapshot?

    /// Eligible windows on the current Space, across all displays.
    ///
    /// A window is eligible when it's a standard window (not a panel, sheet or
    /// popover), is on screen in the current Space, isn't minimized or full
    /// screen, its app isn't hidden, and it isn't one of Ruta's own windows.
    ///
    /// Apps the user chose to ignore are *not* filtered here: that's a policy,
    /// so RutaFeatures applies it from the config.
    ///
    /// - Parameter pids: Only include windows of these processes; nil for all
    ///   regular apps.
    func eligibleWindows(ownedBy pids: Set<ProcessID>?) async throws(WindowQueryError) -> [WindowSnapshot]

    /// Every running regular app, for the app picker and group editor.
    func runningApplications() async -> [RunningApplication]
}

/// Why windows couldn't be read.
public enum WindowQueryError: Error, Hashable, Sendable {
    /// Ruta doesn't have Accessibility permission.
    case accessibilityNotTrusted
}

/// Moves and resizes windows.
public protocol WindowMoving: Sendable {
    /// Moves every window in `plan` and reports where each one ended up.
    ///
    /// A window whose app won't take the exact size (terminals resize in whole
    /// character cells) is centered inside its target frame.
    func apply(_ plan: LayoutPlan) async -> ApplyReport
}

/// Reads the display arrangement.
public protocol ScreenProviding: Sendable {
    func currentLayout() async -> ScreenLayout
}
