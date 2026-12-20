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
        // Read here, during `body`, so SwiftUI evaluates `body` again when the
        // setting changes (in Settings, or by a hand edit of the config file).
        // The binding's getter alone isn't enough: SwiftUI calls it later,
        // outside the evaluation it tracks.
        let _ = environment.configuration.config.general.showMenuBarIcon

        // The title is what VoiceOver says for the icon; the menu bar shows
        // only the image.
        MenuBarExtra("Ruta", image: "MenuBarIcon", isInserted: menuBarIconShown(in: environment)) {
            MenuBarContent()
                .rutaEnvironment(environment)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .rutaEnvironment(environment)
        }

        Window("Ruta", id: OnboardingWindow.sceneID) {
            OnboardingWindow()
                .rutaEnvironment(environment)
        }
        // The headline says it all, so the title bar shows no title and takes
        // the window's background.
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        // Floats above other apps' windows, so System Settings doesn't cover
        // the steps the user is following there (see `SystemSettingsCompanion`).
        .windowLevel(.floating)
        // Opened from code only: at launch when Ruta has no access, and when
        // a command needs access. Never on its own at launch, never restored
        // from last time, and never for a URL (SwiftUI would otherwise show
        // it to handle every `ruta://` URL).
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .handlesExternalEvents(matching: [])
    }

    /// Whether the menu bar icon shows: the General setting "Show menu bar
    /// icon". A binding because `MenuBarExtra` writes back to it when the
    /// user Command-drags the icon out of the menu bar; the write goes
    /// through the config, so it's saved like every other change, even when
    /// it comes before the config file has loaded (``ConfigController``
    /// makes such a change again on top of the file).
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
