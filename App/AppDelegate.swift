import AppKit
import RutaCore
import RutaFeatures

/// Receives the app-level events SwiftUI has no scene API for: launch,
/// quit, reopen, and URLs.
///
/// It owns the ``AppEnvironment``, so the environment exists from the very
/// start: macOS can deliver the URL that launched Ruta before
/// `applicationDidFinishLaunching(_:)`, and that URL's command must have a
/// dispatcher to wait in.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Everything Ruta runs on. `RutaApp` reads it to inject the environment
    /// into its scenes.
    let environment = AppEnvironment()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if environment.accessibility.access == .none {
            environment.scenes.showOnboarding()
        }
        Task {
            await environment.start()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        environment.stop()
    }

    /// Opening Ruta again (from Finder, Spotlight or the Dock) shows
    /// Settings. That's the way back when the menu bar icon is hidden.
    ///
    /// Returns false because Ruta has handled it: AppKit's default would try
    /// to open a new window of its own.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        environment.scenes.showSettings()
        return false
    }

    /// Carries out `ruta://` URLs (`ruta-dev://` in Debug builds).
    ///
    /// Handled here rather than with SwiftUI's `onOpenURL`, which only fires
    /// in a scene that's open: Ruta usually has no window open, and the
    /// onboarding window is kept from handling URLs at all
    /// (`handlesExternalEvents(matching: [])`), so a URL never opens it.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            environment.urls.handle(url)
        }
    }
}
