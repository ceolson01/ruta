import ApplicationServices

/// The Accessibility notifications Ruta observes in other apps.
///
/// An `AXObserver` callback receives each notification as a bare string, such
/// as `"AXWindowMoved"` (`kAXWindowMovedNotification`). This enum gives the few
/// that Ruta uses a type, so the code that reacts to them can `switch` over every
/// case instead of comparing strings.
enum AXNotification: CaseIterable, Hashable, Sendable {
    /// A window opened. The callback's element is the new window.
    case windowCreated
    /// The app's focused window changed. The callback's element is the newly
    /// focused window.
    case focusedWindowChanged
    /// The element was destroyed; for a window, it closed. Once this arrives,
    /// the element can no longer be asked anything, including its window ID.
    case elementDestroyed
    case windowMoved
    case windowResized
    /// The window was minimized into the Dock.
    case windowMiniaturized
    /// The window was restored from the Dock.
    case windowDeminiaturized

    /// Registered once per app, on the application element.
    ///
    /// On the app element they fire for every window, including windows that
    /// don't exist yet, which is how Ruta learns about new ones.
    static let applicationLevel: [AXNotification] = [.windowCreated, .focusedWindowChanged]

    /// Registered on each window element: the windows found when an observer
    /// attaches, and every window created after that.
    ///
    /// Registering on the window, not the app, means each callback is about one
    /// window Ruta is tracking, rather than any element anywhere in the app.
    static let windowLevel: [AXNotification] = [
        .elementDestroyed, .windowMoved, .windowResized, .windowMiniaturized, .windowDeminiaturized,
    ]

    /// The name Accessibility uses for this notification.
    var name: String {
        switch self {
        case .windowCreated: kAXWindowCreatedNotification
        case .focusedWindowChanged: kAXFocusedWindowChangedNotification
        case .elementDestroyed: kAXUIElementDestroyedNotification
        case .windowMoved: kAXWindowMovedNotification
        case .windowResized: kAXWindowResizedNotification
        case .windowMiniaturized: kAXWindowMiniaturizedNotification
        case .windowDeminiaturized: kAXWindowDeminiaturizedNotification
        }
    }

    /// The notification with this Accessibility name, or nil for one Ruta
    /// doesn't observe.
    init?(name: String) {
        guard let match = Self.allCases.first(where: { $0.name == name }) else { return nil }
        self = match
    }
}
