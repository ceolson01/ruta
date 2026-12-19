import RutaCore
import RutaFeatures
import SwiftUI

/// Ruta's entry point.
///
/// Ruta is a menu bar app: `LSUIElement` in Info.plist keeps it out of the
/// Dock and the app switcher. Its scenes are the menu bar menu, the Settings
/// window and the Accessibility onboarding window. The app delegate owns the
/// ``AppEnvironment`` (see ``AppDelegate`` for why), and every scene gets the
/// actions and live state views use through `rutaEnvironment(_:)`.
@main
struct RutaApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    // SwiftUI's actions for opening scenes. The app's own environment has
    // them before the app finishes launching.
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some Scene {
        let environment = appDelegate.environment
        // SwiftUI gives an App no lifecycle hook to hand these over in, and
        // the delegate needs them before any view appears (a launch without
        // access opens onboarding). Evaluating `body` happens before
        // `applicationDidFinishLaunching(_:)`, and connecting again on a
        // later evaluation changes nothing.
        let _ = environment.scenes.connect(openWindow: openWindow, openSettings: openSettings)

        MenuBarExtra(isInserted: menuBarIconShown(in: environment)) {
            MenuBarContent()
                .rutaEnvironment(environment)
        } label: {
            Image("MenuBarIcon")
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .rutaEnvironment(environment)
        }

        Window("Welcome to Ruta", id: OnboardingWindow.sceneID) {
            OnboardingWindow()
                .rutaEnvironment(environment)
        }
        .windowResizability(.contentSize)
        // Opened from code only: at launch when Ruta has no access, and when
        // a command needs access. Never on its own at launch, never restored
        // from last time, and never for a URL (SwiftUI would otherwise show
        // it to handle every `ruta://` URL).
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .handlesExternalEvents(matching: [])
    }

    /// Whether the menu bar icon shows: the General setting "Show menu bar
    /// icon". A binding because `MenuBarExtra` can write back to it; any write
    /// goes through the config, so it's saved like every other change.
    /// With the icon hidden, opening Ruta again shows Settings
    /// (``AppDelegate/applicationShouldHandleReopen(_:hasVisibleWindows:)``).
    private func menuBarIconShown(in environment: AppEnvironment) -> Binding<Bool> {
        let configuration = environment.configuration
        return Binding(
            get: { configuration.config.general.showMenuBarIcon },
            set: { isShown in configuration.update { $0.general.showMenuBarIcon = isShown } }
        )
    }
}
