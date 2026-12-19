import SwiftUI

/// Ruta's entry point.
///
/// Ruta is a menu bar app: `LSUIElement` in Info.plist keeps it out of the
/// Dock and the app switcher. Its scenes are the menu bar menu and the
/// Settings window.
@main
struct RutaApp: App {
    var body: some Scene {
        MenuBarExtra("Ruta", systemImage: "square.grid.3x2") {
            MenuBarContent()
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsPlaceholderView()
        }
    }
}
