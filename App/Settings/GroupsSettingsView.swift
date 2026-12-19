import SwiftUI

/// The Groups tab: saved sets of apps that tile together.
struct GroupsSettingsView: View {
    var body: some View {
        SettingsPlaceholderPane(
            title: "Groups",
            summary: "Save sets of apps, such as your editor and terminals, and tile them together.",
            upcoming: [
                "Create, rename and delete groups",
                "Choose and order the apps in a group",
                "A shortcut for each group",
            ])
    }
}

#Preview("Groups") {
    GroupsSettingsView()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
