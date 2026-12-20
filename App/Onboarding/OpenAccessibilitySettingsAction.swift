import AppKit
import SwiftUI

/// A main-actor action that opens Accessibility settings and moves the given
/// window beside System Settings (see ``SystemSettingsCompanion``).
struct OpenAccessibilitySettingsAction {
    private let handler: @MainActor (NSWindow?) -> Void

    /// - Parameter handler: Opens the pane and moves the window it's given.
    init(_ handler: @escaping @MainActor (NSWindow?) -> Void) {
        self.handler = handler
    }

    /// Opens Accessibility settings and moves `window` beside System
    /// Settings. Nil only opens the pane.
    func callAsFunction(movingBeside window: NSWindow?) {
        handler(window)
    }
}

extension EnvironmentValues {
    /// Opens Accessibility settings for onboarding. Injected at the root of
    /// every scene by `rutaEnvironment(_:)`; the default only reports that
    /// it wasn't.
    @Entry var openAccessibilitySettings = OpenAccessibilitySettingsAction { _ in
        MissingEnvironmentAction.reportMissing("openAccessibilitySettings")
    }
}
