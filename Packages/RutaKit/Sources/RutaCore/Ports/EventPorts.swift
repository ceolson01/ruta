/// Something that changed in the window system.
///
/// Ruta is event-driven: these events, hotkeys, and user actions are the only
/// things that make it do work. Nothing polls.
public enum SystemEvent: Hashable, Sendable {
    /// A window appeared in the app with the given process ID.
    case windowCreated(WindowID, ProcessID)
    /// A window closed.
    case windowDestroyed(WindowID)
    /// A window changed position, by the user or by an app.
    case windowMoved(WindowID)
    /// A window changed size.
    case windowResized(WindowID)
    /// A window was minimized into the Dock.
    case windowMinimized(WindowID)
    /// A minimized window came back.
    case windowDeminimized(WindowID)
    /// The focused window changed. Nil when the app has no focused window.
    case focusedWindowChanged(WindowID?, ProcessID)

    /// A regular app started running.
    case applicationLaunched(RunningApplication)
    /// An app quit; its windows are gone.
    case applicationTerminated(ProcessID)
    /// An app became frontmost.
    case applicationActivated(ProcessID)
    /// An app was hidden (Command-H); its windows are not visible.
    case applicationHidden(ProcessID)
    /// A hidden app was shown again.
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
public enum AccessibilityAccess: Hashable, Sendable, CustomStringConvertible {
    /// No access: Ruta can't read or move any window.
    case none
    /// Allowed for some apps only. Windows of the other apps are skipped.
    case someApps
    /// Allowed for every app.
    case allApps

    /// Whether Ruta can control at least some apps.
    public var isGranted: Bool { self != .none }

    /// A readable form for log lines: "none", "some apps" or "all apps".
    public var description: String {
        switch self {
        case .none: "none"
        case .someApps: "some apps"
        case .allApps: "all apps"
        }
    }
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

    /// A new stream that yields Ruta's access level each time the system's
    /// Accessibility settings change *without* changing it: the user allowed
    /// or removed a different app, often another copy of Ruta (Ruta and
    /// Ruta Dev are separate apps to macOS).
    ///
    /// Onboarding uses it to say a change missed Ruta, instead of leaving the
    /// user to wonder why nothing happened. Changes to Ruta's own level
    /// arrive through ``accessChanges()``, never here, and only changes that
    /// happen after the stream is created are reported.
    ///
    /// The system's own check can lag behind a grant (see
    /// `AccessibilityPermissionMonitor`), so the real monitor confirms with
    /// another app before reporting a miss. Still, treat it as "missed so
    /// far": a later change through ``accessChanges()`` supersedes it.
    func settingsChangesThatMissedRuta() -> AsyncStream<AccessibilityAccess>

    /// Asks the system to prompt the user for access, where the system allows
    /// it.
    ///
    /// Before macOS 27.3 this shows the system's alert and adds Ruta to the
    /// Accessibility list. From 27.3 the system prompts only apps with Apple's
    /// assistive-technology entitlement, so it does nothing and the user adds
    /// Ruta in System Settings. A change, if the user makes one, arrives
    /// through ``accessChanges()``.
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
