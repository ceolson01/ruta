/// Something that changed in the window system.
///
/// Ruta is event-driven: these events, hotkeys, and user actions are the only
/// things that make it do work. Nothing polls.
public enum SystemEvent: Hashable, Sendable {
    case windowCreated(WindowID, ProcessID)
    case windowDestroyed(WindowID)
    case windowMoved(WindowID)
    case windowResized(WindowID)
    case windowMinimized(WindowID)
    case windowDeminimized(WindowID)
    /// The focused window changed. Nil when the app has no focused window.
    case focusedWindowChanged(WindowID?, ProcessID)

    case applicationLaunched(RunningApplication)
    case applicationTerminated(ProcessID)
    case applicationActivated(ProcessID)
    case applicationHidden(ProcessID)
    case applicationUnhidden(ProcessID)

    /// The user switched to another Space (virtual desktop).
    case activeSpaceChanged
    /// A display was connected, disconnected, rearranged or resized.
    case displaysChanged
}

/// A source of ``SystemEvent``s.
public protocol SystemEventSource: Sendable {
    /// A new, independent stream of events.
    ///
    /// Every stream gets every event that happens after it's created, so
    /// several features can listen at once. A stream ends when its consuming
    /// task is cancelled.
    func events() -> AsyncStream<SystemEvent>
}

/// How much Accessibility access Ruta has.
///
/// Since macOS 27.3 the user can allow Accessibility for some apps only, and
/// each app then accepts or refuses Ruta's requests on its own.
public enum AccessibilityAccess: Hashable, Sendable {
    /// No access: Ruta can't read or move any window.
    case none
    /// Allowed for some apps only. Windows of the other apps are skipped.
    case someApps
    /// Allowed for every app.
    case allApps

    /// Whether Ruta can control at least some apps.
    public var isGranted: Bool { self != .none }
}

/// Accessibility permission, which Ruta needs to read and move other apps'
/// windows.
public protocol AccessibilityAuthorizing: Sendable {
    /// How much access Ruta has right now. Read fresh on every access: the
    /// user can change it at any moment.
    var access: AccessibilityAccess { get }

    /// A new stream of the access level: the current value first, then each
    /// change, and never the same value twice in a row.
    ///
    /// Onboarding and command gating follow it, so they react when the user
    /// grants or revokes access in System Settings.
    func accessChanges() -> AsyncStream<AccessibilityAccess>

    /// Shows the system prompt that sends the user to System Settings.
    ///
    /// On macOS 27.3 and later the prompt asks for every app, because a
    /// window manager needs to reach them all. A change, if the user makes
    /// one, arrives through ``accessChanges()``.
    func requestAccess()
}

/// Loads and saves ``RutaConfig``.
public protocol ConfigStoring: Sendable {
    /// Loads the saved config, or the default if none has been saved.
    func load() async throws -> RutaConfig

    /// Saves `config`, atomically.
    func save(_ config: RutaConfig) async throws

    /// Emits the new config whenever the file is changed from outside Ruta,
    /// for example edited by hand. Ruta's own saves don't emit.
    func externalChanges() -> AsyncStream<RutaConfig>
}
