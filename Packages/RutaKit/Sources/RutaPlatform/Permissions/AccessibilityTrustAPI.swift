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

    /// The real calls.
    static let system = AccessibilityTrustAPI(access: currentAccess, prompt: showPrompt)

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
