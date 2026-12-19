import RutaCore

/// Decides when ``SystemEventMonitor`` attaches and detaches its per-app
/// `AXObserver`s.
///
/// The policy is pure: it hears about trust changes and workspace
/// notifications and answers with an ``Action``, which the monitor carries out
/// on the AX thread. Keeping the decisions here means they're tested without
/// Accessibility.
///
/// The rules:
/// - Nothing attaches until Accessibility is trusted: every observer call would
///   fail without it.
/// - When trust is granted, attach to every eligible running app. When it's
///   revoked, detach everything.
/// - While trusted, attach when an eligible app launches **or activates**.
///   Attaching to an app that's already observed does nothing, so activation is
///   a cheap, event-driven second chance for apps that couldn't answer
///   Accessibility right at launch, or that became regular apps after
///   launching.
/// - Detach when any app terminates, eligible or not: an app can stop being a
///   regular app after Ruta attached to it, and its observer must still go.
struct ObserverAttachmentPolicy {
    /// A change to make to the set of observed apps.
    enum Action: Hashable, Sendable {
        /// Observe these apps. Apps already observed are skipped.
        case attach([RunningApplication])
        /// Stop observing the app with this process ID; it terminated.
        case detach(ProcessID)
        /// Stop observing every app; Ruta lost the permission.
        case detachAll
    }

    /// Ruta's own process, which is never observed.
    let ownPID: ProcessID
    /// Whether Ruta has Accessibility permission, as last reported.
    private(set) var isTrusted = false

    init(ownPID: ProcessID) {
        self.ownPID = ownPID
    }

    /// Records a trust change.
    ///
    /// - Parameter runningApplications: Every running app. Only read when trust
    ///   was just granted.
    /// - Returns: What to do, or nil when nothing changes.
    mutating func trustChanged(
        to trusted: Bool,
        runningApplications: @autoclosure () -> [WorkspaceApplication]
    ) -> Action? {
        guard trusted != isTrusted else { return nil }
        isTrusted = trusted
        guard trusted else { return .detachAll }
        let eligible = runningApplications().filter { $0.isEligible(ownPID: ownPID) }
        return eligible.isEmpty ? nil : .attach(eligible.map(\.runningApplication))
    }

    /// What to do about a workspace or display notification, or nil for nothing.
    ///
    /// - Parameter application: The app the notification is about, if it named one.
    func action(for notification: SystemNotification, application: WorkspaceApplication?) -> Action? {
        guard isTrusted, case .application(let kind) = notification, let application else { return nil }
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
