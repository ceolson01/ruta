import AppKit
import RutaCore

/// One running app as `NSWorkspace` reports it, copied into a plain value.
///
/// Two parts of RutaPlatform need the same facts about running apps: the
/// window service (which apps to read, which one is in front) and the event
/// monitor (which apps to report and observe). Copying the facts out of
/// `NSRunningApplication` in this one place means both agree on an app's
/// name and on which apps Ruta works with. RutaCore's ``RunningApplication``
/// compares names too, so two different spellings of the same app's name
/// would make the same app look like two.
///
/// Being a plain value, it also lets the rules built on it be tested with
/// made-up apps instead of real processes.
struct WorkspaceApplication: Hashable, Sendable {
    let pid: ProcessID
    /// Nil for an app without a bundle, such as a bare executable.
    let bundleID: String?
    /// The name to show. See ``displayName(localizedName:executableName:bundleID:pid:)``.
    let name: String
    /// Whether this is a regular app: one with a Dock icon that can have
    /// ordinary windows (`activationPolicy == .regular`). Menu bar extras,
    /// agents and background processes are not.
    let isRegular: Bool
    /// Whether the user hid the app (⌘H). A hidden app's windows are invisible.
    let isHidden: Bool

    /// Whether Ruta works with this app at all: it reports the app's events,
    /// observes its windows, and may lay them out. True for a regular app
    /// that isn't Ruta itself.
    ///
    /// Ruta is normally a menu bar agent and not regular anyway, but it may
    /// become regular while its Settings window is open (so the window shows
    /// in the app switcher). Its own windows must still never be tiled.
    func isEligible(ownPID: ProcessID) -> Bool {
        isRegular && pid != ownPID
    }

    /// The RutaCore value for this app.
    var runningApplication: RunningApplication {
        RunningApplication(pid: pid, bundleID: bundleID, name: name)
    }
}

// MARK: - Reading from AppKit

extension WorkspaceApplication {
    /// Copies the facts out of an AppKit running application.
    ///
    /// On the main actor because AppKit updates the facts that change over
    /// time, such as whether the app is hidden, on the main run loop. Read
    /// there, they agree with the workspace notification being handled.
    @MainActor
    init(_ running: NSRunningApplication) {
        let pid = running.processIdentifier
        self.init(
            pid: pid,
            bundleID: running.bundleIdentifier,
            name: Self.displayName(
                localizedName: running.localizedName,
                executableName: running.executableURL?.lastPathComponent,
                bundleID: running.bundleIdentifier,
                pid: pid
            ),
            isRegular: running.activationPolicy == .regular,
            isHidden: running.isHidden
        )
    }

    /// Every app `workspace` lists as running, minus any that quit since.
    ///
    /// An app can quit between AppKit building the list and Ruta reading it;
    /// such an entry has nothing left to read or observe.
    @MainActor
    static func allRunning(in workspace: NSWorkspace) -> [WorkspaceApplication] {
        workspace.runningApplications.filter { !$0.isTerminated }.map(WorkspaceApplication.init)
    }

    /// The name to show for an app.
    ///
    /// `localizedName` is missing, or empty, only for unusual processes such
    /// as a bare executable. The fallbacks still say which process it is: the
    /// executable's file name, then the bundle ID, then the process ID. An
    /// empty value counts as missing at every step.
    static func displayName(
        localizedName: String?, executableName: String?, bundleID: String?, pid: ProcessID
    ) -> String {
        [localizedName, executableName, bundleID]
            .lazy
            .compactMap { $0 }
            .first { !$0.isEmpty } ?? "Process \(pid)"
    }
}
