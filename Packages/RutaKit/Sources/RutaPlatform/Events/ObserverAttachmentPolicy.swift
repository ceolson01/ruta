import RutaCore

/// Decides when ``SystemEventMonitor`` attaches and detaches its per-app
/// `AXObserver`s.
///
/// The policy is pure: it hears about Accessibility access changes and
/// workspace notifications and answers with an ``Action``, which the monitor
/// carries out on the AX thread. Keeping the decisions here means they're
/// tested without Accessibility.
///
/// The rules:
/// - Nothing attaches without Accessibility access: every observer call would
///   fail.
/// - When access is granted, or moves between some apps and all apps, attach
///   to every eligible running app. When access is revoked entirely, detach
///   everything.
/// - While access is granted, attach when an eligible app launches **or
///   activates**. Attaching to an app that's already observed does nothing,
///   so activation is a cheap, event-driven second chance for apps that
///   couldn't answer Accessibility right at launch, that became regular apps
///   after launching, or that the user allowed since (with access for some
///   apps only, an app that refuses Ruta fails to attach until then).
/// - Detach when any app terminates, eligible or not: an app can stop being a
///   regular app after Ruta attached to it, and its observer must still go.
struct ObserverAttachmentPolicy {
    /// A change to make to the set of observed apps.
    enum Action: Hashable, Sendable {
        /// Observe these apps. Apps already observed are skipped.
        case attach([RunningApplication])
        /// Stop observing the app with this process ID; it terminated.
        case detach(ProcessID)
        /// Stop observing every app; Ruta lost all Accessibility access.
        case detachAll
    }

    /// Ruta's own process, which is never observed.
    let ownPID: ProcessID
    /// Ruta's Accessibility access, as last reported.
    private(set) var access = AccessibilityAccess.none

    init(ownPID: ProcessID) {
        self.ownPID = ownPID
    }

    /// Records a change in Accessibility access.
    ///
    /// Any change that leaves access granted attaches every eligible app.
    /// Apps already observed are skipped, so this only reaches apps that
    /// weren't observed yet: all of them when access was just granted, or
    /// the newly allowed ones when access grew from some apps to all. When it
    /// shrinks from all apps to some, Ruta can't tell which apps now refuse;
    /// their observers simply stop hearing from them, and go when the app
    /// quits or access is revoked entirely.
    ///
    /// - Parameter runningApplications: Every running app. Only read when the
    ///   change leaves access granted.
    /// - Returns: What to do, or nil when nothing changes.
    mutating func accessChanged(
        to newAccess: AccessibilityAccess,
        runningApplications: @autoclosure () -> [WorkspaceApplication]
    ) -> Action? {
        guard newAccess != access else { return nil }
        access = newAccess
        guard newAccess.isGranted else { return .detachAll }
        let eligible = runningApplications().filter { $0.isEligible(ownPID: ownPID) }
        return eligible.isEmpty ? nil : .attach(eligible.map(\.runningApplication))
    }

    /// What to do about a workspace or display notification, or nil for nothing.
    ///
    /// - Parameter application: The app the notification is about, if it named one.
    func action(for notification: SystemNotification, application: WorkspaceApplication?) -> Action? {
        guard access.isGranted, case .application(let kind) = notification, let application else { return nil }
        switch kind {
        case .launched, .activated:
            return application.isEligible(ownPID: ownPID) ? .attach([application.runningApplication]) : nil
        case .terminated:
            return .detach(application.pid)
        case .hidden, .unhidden:
            return nil
        }
    }
}
