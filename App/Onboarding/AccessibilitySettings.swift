import AppKit
import RutaFeatures

/// The System Settings pane where the user turns Accessibility on for Ruta,
/// and the one way Ruta sends them there. Onboarding goes through
/// ``SystemSettingsCompanion``, which also keeps its window beside the pane.
enum AccessibilitySettings {
    /// Privacy & Security ▸ Accessibility.
    static let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")

    /// Asks for access where the system allows it, then opens the list where
    /// the user grants it.
    ///
    /// Opening the pane is what the user needs either way. Before macOS 27.3
    /// the request adds Ruta to the list, but the system shows its alert only
    /// the first time, so a button that only asked would look broken. From
    /// 27.3 the request does nothing (see `AccessibilityAuthorizing.requestAccess()`), and
    /// the user adds Ruta with + in that pane.
    @MainActor
    static func open(requestingAccessWith status: AccessibilityStatus) {
        status.requestAccess()
        if let url {
            NSWorkspace.shared.open(url)
        }
    }
}
