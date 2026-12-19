import SwiftUI

/// The Shortcuts tab: a recorder for every snap and tile command.
struct ShortcutsSettingsView: View {
    var body: some View {
        SettingsPlaceholderPane(
            title: "Shortcuts",
            summary: "Choose a keyboard shortcut for every snap and tile command.",
            upcoming: [
                "Shortcut recorders for each snap action",
                "Shortcuts for the tile commands",
                "Reset to the default shortcuts",
            ])
    }
}

#Preview("Shortcuts") {
    ShortcutsSettingsView()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
