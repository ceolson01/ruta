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

    /// Stops everything, then lets Ruta quit once the config's last change
    /// is on disk, so a setting changed just before quitting isn't lost.
    ///
    /// `.terminateLater` keeps the app running until the reply; macOS shows
    /// no UI meanwhile. Saving one small file takes moments, and nothing
    /// here waits on a timer.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        environment.stop()
        Task {
            await environment.finishSaving()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Keeps Ruta running when its last window closes: it's a menu bar app,
    /// and its hotkeys work with no window open.
    ///
    /// SwiftUI otherwise quits the app when the onboarding or Settings window
    /// closes. It treats a menu bar extra as keeping the app open only when
    /// the extra can't be hidden. Ruta's can be (the General setting "Show
    /// menu bar icon" binds `MenuBarExtra(isInserted:)`), so SwiftUI counts
    /// it out even while the icon is showing. A test app with Ruta's scenes
    /// quit when either window closed, and only removing `isInserted:`
    /// changed that. Answering here applies whether the icon shows or not.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Opening Ruta again (from Finder, Spotlight or the Dock) shows
    /// Settings. That's the way back when the menu bar icon is hidden: the
    /// General tab's "Show menu bar icon" setting brings it back.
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
