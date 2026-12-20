import RutaCore
import RutaFeatures
import SwiftUI

/// The Groups submenu: one item per saved group, in the config's order, and
/// a way into the Groups settings tab.
struct GroupsMenu: View {
    @Environment(ConfigController.self) private var configController
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Menu {
            let groups = configController.config.groups
            if groups.isEmpty {
                Text("No groups yet")
            } else {
                ForEach(groups) { group in
                    ActionMenuItem(action: .command(.tile(.group(group.id))), title: group.displayName)
                }
            }
            Divider()
            Button("Edit Groups…", systemImage: SettingsTab.groups.symbolName) {
                SettingsOpener(openSettings)(tab: .groups)
            }
        } label: {
            Label {
                Text("Groups")
            } icon: {
                Image(.tileGroup)
            }
        }
    }
}

#Preview("No groups") {
    GroupsMenu().padding().previewEnvironment()
}

#Preview("Two groups") {
    GroupsMenu()
        .previewEnvironment(
            config: {
                var config = RutaConfig.default
                config.groups = [
                    AppGroup(name: "Writing", apps: []),
                    AppGroup(name: "", apps: []),
                ]
                return config
            }()
        )
        .padding()
}
