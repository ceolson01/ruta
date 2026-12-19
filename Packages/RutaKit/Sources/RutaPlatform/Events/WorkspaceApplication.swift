import AppKit
import RutaCore

/// The facts about a running app that event handling needs, copied out of
/// `NSRunningApplication`.
///
/// A plain value, so the rules that use it (``SystemNotification`` mapping and
/// ``ObserverAttachmentPolicy``) can be tested without real processes.
struct WorkspaceApplication: Hashable, Sendable {
    let pid: ProcessID
    let bundleID: String?
    let name: String
    /// Whether this is a regular app: one with a Dock icon that can have
    /// ordinary windows (`activationPolicy == .regular`). Menu bar extras,
    /// agents and background processes are not.
    let isRegular: Bool

    /// Whether Ruta reports this app's events and observes its windows: it's a
    /// regular app, and it isn't Ruta itself.
    ///
    /// Ruta is normally a menu bar agent and not regular anyway, but it may
    /// become regular while its Settings window is open (so the window shows in
    /// the app switcher). Its own windows must still never be tiled.
    func isEligible(ownPID: ProcessID) -> Bool {
        isRegular && pid != ownPID
    }

    /// The RutaCore value for this app.
    var runningApplication: RunningApplication {
        RunningApplication(pid: pid, bundleID: bundleID, name: name)
    }
}

extension WorkspaceApplication {
    /// Copies the facts out of an AppKit running application.
    init(_ application: NSRunningApplication) {
        let pid = application.processIdentifier
        self.init(
            pid: pid,
            bundleID: application.bundleIdentifier,
            name: application.localizedName ?? application.executableURL?.lastPathComponent ?? "Process \(pid)",
            isRegular: application.activationPolicy == .regular
        )
    }
}
