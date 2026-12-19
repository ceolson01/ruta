import SwiftUI

/// The General tab: launch at login, menu bar icon and permissions.
struct GeneralSettingsView: View {
    var body: some View {
        SettingsPlaceholderPane(
            title: "General",
            summary: "Everyday behaviour: how Ruta starts and how it looks in the menu bar.",
            upcoming: [
                "Launch Ruta at login",
                "Show or hide the menu bar icon",
                "Accessibility permission status",
            ])
    }
}

#Preview("General") {
    GeneralSettingsView()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
