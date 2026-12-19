import SwiftUI

/// The Settings window: one tab per area, remembering the last tab used.
struct SettingsView: View {
    /// The selected tab, persisted so Settings reopens where it was left.
    @AppStorage(SettingsTab.storageKey) private var selection = SettingsTab.general

    var body: some View {
        TabView(selection: $selection) {
            tab(.general) { GeneralSettingsView() }
            tab(.shortcuts) { ShortcutsSettingsView() }
            tab(.tiling) { TilingSettingsView() }
            tab(.groups) { GroupsSettingsView() }
            tab(.snapAreas) { SnapAreasSettingsView() }
            tab(.about) { AboutView() }
        }
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
        .tint(Theme.accent)
    }

    /// Wraps a tab's content with its label and selection tag, so the list
    /// above stays one line per tab.
    private func tab(_ tab: SettingsTab, @ViewBuilder content: () -> some View) -> some View {
        content()
            .tabItem { Label(tab.title, systemImage: tab.symbolName) }
            .tag(tab)
    }
}

#Preview("Settings") {
    SettingsView().previewEnvironment()
}
