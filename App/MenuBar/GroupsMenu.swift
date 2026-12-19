import RutaCore
import RutaFeatures
import SwiftUI

/// The Groups submenu: one item per saved group, in the config's order, and
/// a way into the Groups settings tab.
struct GroupsMenu: View {
    @Environment(\.configController) private var configController
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Menu("Groups", systemImage: TileScope.group(UUID()).symbolName) {
            let groups = configController.config.groups
            if groups.isEmpty {
                Text("No groups yet")
            } else {
                ForEach(groups) { group in
                    GroupMenuItem(group: group)
                }
            }
            Divider()
            Button("Edit Groups…", systemImage: SettingsTab.groups.symbolName) {
                SettingsOpener(openSettings)(tab: .groups)
            }
        }
    }
}

/// One group in the Groups submenu: tiles the group, showing its hotkey.
private struct GroupMenuItem: View {
    @Environment(\.performCommand) private var performCommand
    @Environment(\.hotkeyCatalog) private var hotkeyCatalog

    let group: AppGroup

    var body: some View {
        let command = RutaCommand.tile(.group(group.id))
        HotkeyHintButton(
            title: group.name.isEmpty ? "Untitled Group" : group.name, symbolName: command.symbolName,
            hotkey: hotkeyCatalog.entry(for: .command(command))?.name
        ) {
            performCommand(command)
        }
    }
}

#Preview("No groups") {
    GroupsMenu().padding()
}

#Preview("Two groups") {
    GroupsMenu()
        .environment(
            \.configController,
            .preview(
                {
                    var config = RutaConfig.default
                    config.groups = [
                        AppGroup(name: "Writing", apps: []),
                        AppGroup(name: "", apps: []),
                    ]
                    return config
                }())
        )
        .padding()
}
