import AppKit
import RutaCore
import SwiftUI
import os

/// Opens Ruta's SwiftUI windows from code that isn't a view: the app
/// delegate (reopening the app opens Settings) and command feedback (a
/// command that needs Accessibility opens onboarding).
///
/// SwiftUI hands out its scene-opening actions only through the
/// environment, and the old AppKit route (`showSettingsWindow:`) no longer
/// opens a SwiftUI Settings scene. `RutaApp` reads both actions from its own
/// environment, which has them before the app finishes launching, and
/// connects them here with ``connect(openWindow:openSettings:)``.
///
/// Ruta is an `LSUIElement` app, so it's never the active app on its own,
/// and a window it opens would appear behind the frontmost app's windows.
/// Every `show` method activates Ruta too.
final class ScenePresenter {
    private var openWindow: OpenWindowAction?
    private var openSettings: OpenSettingsAction?
    private let logger = Logger.ruta(.app)

    /// Receives SwiftUI's scene actions. Safe to call again: the actions are
    /// the app's, the same each time.
    func connect(openWindow: OpenWindowAction, openSettings: OpenSettingsAction) {
        self.openWindow = openWindow
        self.openSettings = openSettings
    }

    /// Opens the Accessibility onboarding window, or brings it to the front.
    func showOnboarding() {
        guard let openWindow else {
            logger.fault("Cannot show onboarding: the scene actions aren't connected")
            return
        }
        openWindow(id: OnboardingWindow.sceneID)
        NSApp.activate()
    }

    /// Opens Settings on the tab used last, or brings it to the front.
    func showSettings() {
        guard let openSettings else {
            logger.fault("Cannot show Settings: the scene actions aren't connected")
            return
        }
        openSettings()
        NSApp.activate()
    }
}
