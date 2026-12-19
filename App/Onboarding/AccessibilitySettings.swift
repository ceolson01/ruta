import AppKit
import RutaFeatures

/// The System Settings pane where the user turns Accessibility on for Ruta,
/// and the one way Ruta sends them there.
enum AccessibilitySettings {
    /// Privacy & Security ▸ Accessibility.
    static let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")

    /// Adds Ruta to the Accessibility list, then opens that list so the user
    /// can switch it on.
    ///
    /// Asking alone isn't enough. macOS shows its "would like to control this
    /// computer" alert only the first time an app asks; every later request
    /// returns without showing anything, so a button that only asked would
    /// look broken. The request still matters: it's what puts Ruta in the
    /// list. On that first time the alert may appear too, and it points to
    /// the same pane.
    @MainActor
    static func open(requestingAccessWith status: AccessibilityStatus) {
        status.requestAccess()
        if let url {
            NSWorkspace.shared.open(url)
        }
    }
}
