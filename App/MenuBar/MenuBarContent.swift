import SwiftUI

/// The menu shown when the menu bar icon is clicked.
///
/// Wave 0 skeleton: Wave 1's `app-shell` slice adds the real structure and
/// Wave 2 wires the items to commands.
struct MenuBarContent: View {
    var body: some View {
        SettingsLink {
            Text("Settings…")
        }
        .keyboardShortcut(",")

        Divider()

        Button("Quit Ruta") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
