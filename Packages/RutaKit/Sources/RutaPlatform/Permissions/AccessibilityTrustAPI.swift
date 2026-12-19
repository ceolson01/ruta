import ApplicationServices

/// The two system calls behind Accessibility permission: checking it, and
/// asking the user for it.
///
/// ``AccessibilityPermissionMonitor`` takes them as a value instead of calling
/// them directly, so tests can substitute a fake permission. A test must never
/// read the real permission (the result depends on the machine) or show the
/// real prompt.
struct AccessibilityTrustAPI: Sendable {
    /// Whether this process is a trusted Accessibility client right now.
    var isTrusted: @Sendable () -> Bool
    /// Shows the system prompt that sends the user to System Settings. Returns
    /// right away; the prompt appears asynchronously.
    var prompt: @Sendable () -> Void

    /// The real calls.
    static let system = AccessibilityTrustAPI(
        isTrusted: { AXIsProcessTrusted() },
        prompt: { _ = AXIsProcessTrustedWithOptions(promptOptions() as CFDictionary) }
    )

    /// Options for `AXIsProcessTrustedWithOptions` that show the prompt.
    private static func promptOptions() -> [String: Any] {
        // The key is `kAXTrustedCheckOptionPrompt`. The header declares that
        // constant without `const`, so Swift imports it as a mutable global
        // `var`, and Swift 6 rejects reading one as a data race risk. Its
        // documented value is used instead.
        var options: [String: Any] = ["AXTrustedCheckOptionPrompt": true]
        // macOS 27.3 lets the user allow Accessibility per app. A window
        // manager needs every app, so ask for all of them explicitly.
        if #available(macOS 27.3, *) {
            options[kAXTrustedCheckOptionTargetBundleIdentifier as String] = kAXTrustedCheckTargetAllApplications
        }
        return options
    }
}
