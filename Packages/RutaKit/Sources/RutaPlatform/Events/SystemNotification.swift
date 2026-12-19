import AppKit
import RutaCore

/// The AppKit notifications ``SystemEventMonitor`` observes.
enum SystemNotification: Hashable, Sendable {
    /// Something happened to an app. The notification's `userInfo` names the
    /// app under `NSWorkspace.applicationUserInfoKey`.
    case application(ApplicationNotification)
    /// The user switched to another Space (virtual desktop).
    case activeSpaceChanged
    /// A display was connected, disconnected, rearranged or resized.
    case screenParametersChanged

    /// The app lifecycle notifications `NSWorkspace` posts.
    enum ApplicationNotification: CaseIterable, Hashable, Sendable {
        case launched
        case terminated
        case activated
        case hidden
        case unhidden
    }

    /// Which notification center posts a notification.
    enum Center: Hashable, Sendable {
        /// `NSWorkspace.shared.notificationCenter`. Workspace notifications are
        /// posted only there, never to `NotificationCenter.default`.
        case workspace
        /// `NotificationCenter.default`, where Ruta's own `NSApplication`
        /// posts its notifications.
        case application
    }

    /// The notification's name.
    var name: Notification.Name {
        switch self {
        case .application(.launched): NSWorkspace.didLaunchApplicationNotification
        case .application(.terminated): NSWorkspace.didTerminateApplicationNotification
        case .application(.activated): NSWorkspace.didActivateApplicationNotification
        case .application(.hidden): NSWorkspace.didHideApplicationNotification
        case .application(.unhidden): NSWorkspace.didUnhideApplicationNotification
        case .activeSpaceChanged: NSWorkspace.activeSpaceDidChangeNotification
        case .screenParametersChanged: NSApplication.didChangeScreenParametersNotification
        }
    }

    /// The center that posts it.
    var center: Center {
        switch self {
        case .application, .activeSpaceChanged: .workspace
        case .screenParametersChanged: .application
        }
    }

    /// The ``SystemEvent`` this notification becomes, or nil when Ruta ignores it.
    ///
    /// App notifications count only for eligible apps: regular apps other than
    /// Ruta (see ``WorkspaceApplication/isEligible(ownPID:)``). Agents and
    /// background processes come and go constantly and never have windows to
    /// tile.
    ///
    /// - Parameter application: The app the notification is about, if it named one.
    func event(for application: WorkspaceApplication?, ownPID: ProcessID) -> SystemEvent? {
        switch self {
        case .activeSpaceChanged:
            return .activeSpaceChanged
        case .screenParametersChanged:
            return .displaysChanged
        case .application(let kind):
            guard let application, application.isEligible(ownPID: ownPID) else { return nil }
            switch kind {
            case .launched: return .applicationLaunched(application.runningApplication)
            case .terminated: return .applicationTerminated(application.pid)
            case .activated: return .applicationActivated(application.pid)
            case .hidden: return .applicationHidden(application.pid)
            case .unhidden: return .applicationUnhidden(application.pid)
            }
        }
    }
}

extension SystemNotification: CaseIterable {
    static var allCases: [SystemNotification] {
        ApplicationNotification.allCases.map(SystemNotification.application) + [
            .activeSpaceChanged, .screenParametersChanged,
        ]
    }
}
