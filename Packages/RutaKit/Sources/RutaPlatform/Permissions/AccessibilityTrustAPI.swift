import AppKit
import ApplicationServices
import RutaCore

/// The system calls behind Accessibility permission: checking how much access
/// Ruta has, and asking the user for more.
///
/// ``AccessibilityPermissionMonitor`` and ``AXWindowService`` take them as a
/// value instead of calling them directly, so tests can substitute a fake
/// permission. A test must never read the real permission (the result
/// depends on the machine) or show the real prompt.
struct AccessibilityTrustAPI: Sendable {
    /// How much Accessibility access this process has right now.
    var access: @Sendable () -> AccessibilityAccess
    /// Asks the system to prompt the user, where it will. Returns right away;
    /// any prompt appears asynchronously.
    var prompt: @Sendable () -> Void
    /// Whether an app Ruta isn't individually allowed to control answers an
    /// Accessibility request from it, which proves access to every app.
    ///
    /// Slower than ``access`` (it messages another app), but it can't lag:
    /// see ``requestConfirmsAccessToAllApps()``. False when nothing could be
    /// proved, which is also the default, for fakes that don't need it.
    var confirmsAccessToAllApps: @Sendable () async -> Bool = { false }

    /// The real calls.
    static let system = AccessibilityTrustAPI(
        access: currentAccess, prompt: showPrompt, confirmsAccessToAllApps: requestConfirmsAccessToAllApps)

    /// Reads the access level from the system.
    ///
    /// Since macOS 27.3 the user can allow Accessibility per app.
    /// `AXIsProcessTrusted()` is then true as soon as *one* app is allowed, so
    /// a second check asks whether Ruta is trusted for every app. Before 27.3
    /// access was all or nothing, and the first check says everything.
    private static func currentAccess() -> AccessibilityAccess {
        guard AXIsProcessTrusted() else { return .none }
        guard #available(macOS 27.3, *) else { return .allApps }
        // The header asks for the constant, not its value.
        let allApplications = [
            kAXTrustedCheckOptionTargetBundleIdentifier as String: kAXTrustedCheckTargetAllApplications
        ]
        return AXIsProcessTrustedWithOptions(allApplications as CFDictionary) ? .allApps : .someApps
    }

    /// Asks an app Ruta isn't individually allowed to control for its role,
    /// the least it can ask for, and says whether the app answered.
    ///
    /// ## Why ask an app
    /// ``currentAccess()`` can lag behind an "Override System Protections"
    /// grant. `AXIsProcessTrusted()` checks that grant together with a request
    /// that, before macOS 27.3, made the system show its prompt, and it
    /// sends that request only once per process while the app is in the
    /// background (it logs `sent=none reason=alreadyNotified`). Until Ruta
    /// becomes active again, it keeps answering from what it knew. So a grant
    /// the user makes in System Settings, with Ruta in the background, isn't
    /// seen until they click Ruta.
    ///
    /// The app that receives a request isn't subject to that: it decides for
    /// itself whether to accept, from the current settings (the header calls
    /// `AXIsProcessTrusted()` "advisory" for this reason). A request that
    /// succeeds is therefore proof. It's made only where it's needed, right
    /// after the user changes the Accessibility list.
    ///
    /// ## Which app
    /// Finder, or the Dock if Finder isn't running: both always run and
    /// always answer. One the user allowed individually ("Choose Apps") is
    /// skipped, since it would answer without access to every app. Without
    /// access, macOS records the refused request but shows nothing, because
    /// Ruta lacks the assistive-technology entitlement (`universalAccessAuthWarn`
    /// logs `phase=notEntitled`).
    private static func requestConfirmsAccessToAllApps() async -> Bool {
        // The lag comes with per-app access. Before macOS 27.3 access was all
        // or nothing, and the system's check sees a change right away.
        guard #available(macOS 27.3, *) else { return false }
        for bundleID in ["com.apple.finder", "com.apple.dock"] {
            let allowedIndividually = [kAXTrustedCheckOptionTargetBundleIdentifier as String: bundleID]
            guard !AXIsProcessTrustedWithOptions(allowedIndividually as CFDictionary),
                let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
            else { continue }
            // Nil when the app couldn't answer at all (it quit, or hung past
            // the messaging timeout): then the next one decides.
            if let answered = await answersRoleRequest(pid: app.processIdentifier) {
                return answered
            }
        }
        return false
    }

    /// Whether the app with process ID `pid` tells Ruta its role: true if it
    /// does, false if it refuses for lack of access, nil if it couldn't say.
    @AXActor
    private static func answersRoleRequest(pid: ProcessID) -> Bool? {
        do {
            _ = try AXElement.application(pid: pid).value(of: .role)
            return true
        } catch .notTrusted {
            return false
        } catch {
            return nil
        }
    }

    /// Shows the system's "would like to control this computer" alert, which
    /// also adds Ruta to the Accessibility list. Before macOS 27.3 only.
    ///
    /// From macOS 27.3 the system shows its prompt only to apps with Apple's
    /// `com.apple.developer.assistive-technology` entitlement, which Ruta
    /// doesn't have. It refuses every other request without showing anything
    /// (`universalAccessAuthWarn` logs `phase=notEntitled`), records the app
    /// as recently denied, and doesn't add it to the list. So on 27.3 Ruta
    /// doesn't ask; the user adds it with + in System Settings, and macOS then
    /// lets them choose between all apps and specific ones.
    private static func showPrompt() {
        if #available(macOS 27.3, *) { return }
        // The key is `kAXTrustedCheckOptionPrompt`. The header declares that
        // constant without `const`, so Swift imports it as a mutable global
        // `var`, and Swift 6 rejects reading one as a data race risk. Its
        // documented value is used instead.
        let options = ["AXTrustedCheckOptionPrompt": true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
}
