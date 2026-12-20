import AppKit
import CoreGraphics
import RutaCore

/// Where System Settings' window is on screen, read without Accessibility.
///
/// Onboarding runs before Ruta has Accessibility access, so it can't ask
/// System Settings for its windows the way it asks other apps. The window
/// list (`CGWindowListCopyWindowInfo`) reports every on-screen window's
/// owner and bounds with no permission at all; only titles need Screen
/// Recording, and this never reads them.
enum SystemSettingsWindow {
    /// System Settings' bundle identifier, unchanged since it was System
    /// Preferences.
    static let bundleIdentifier = "com.apple.systempreferences"

    /// Whether the app with process ID `pid` is System Settings.
    static func isSystemSettings(_ pid: ProcessID) -> Bool {
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == bundleIdentifier
    }

    /// The frame of System Settings' main window, in global display
    /// coordinates. Nil when it isn't running or has no window on screen on
    /// the current Space.
    ///
    /// The main window is its largest ordinary window: sheets, such as the
    /// "Choose Apps" dialog, are separate windows in the list.
    static func frame() -> CGRect? {
        let processIDs = Set(
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
                .map(\.processIdentifier))
        guard !processIDs.isEmpty,
            let windows = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }

        return
            windows
            .filter { window in
                guard let owner = window[kCGWindowOwnerPID as String] as? pid_t else { return false }
                // Layer 0 is where ordinary app windows live; menus, the
                // menu bar and overlays sit on higher layers.
                return processIDs.contains(owner) && (window[kCGWindowLayer as String] as? Int) == 0
            }
            .compactMap { window in
                (window[kCGWindowBounds as String] as? NSDictionary)
                    .flatMap { CGRect(dictionaryRepresentation: $0) }
            }
            .max { $0.area < $1.area }
    }
}
