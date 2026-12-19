import RutaCore
import RutaFeatures
import SwiftUI

/// The Groups tab: saved sets of apps that tile together.
///
/// A list of groups on the left (add, delete, drag to reorder) and the
/// selected group's editor on the right. Every edit is saved at once through
/// ``ConfigController/update(_:)``.
struct GroupsSettingsView: View {
    @Environment(\.configController) private var configController
    @Environment(\.hotkeyCatalog) private var catalog

    @State private var selection: AppGroup.ID?
    @State private var isConfirmingDelete = false

    private var groups: [AppGroup] { configController.config.groups }

    /// The group being edited, if the selection still points at one.
    private var selectedGroup: AppGroup? {
        groups.first { $0.id == selection }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 180)
            Divider()
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .confirmationDialog(
            "Delete \u{201C}\(selectedGroup?.name ?? "")\u{201D}?", isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Delete Group", role: .destructive, action: deleteSelected)
        } message: {
            Text("Its shortcut is removed too. The apps themselves are not affected.")
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach(groups) { group in
                    Text(group.name.isEmpty ? "Untitled Group" : group.name)
                }
                .onMove { source, destination in
                    configController.update { $0.groups.moveGroups(from: source, to: destination) }
                }
            }
            Divider()
            HStack(spacing: Theme.Spacing.xs) {
                Button("Add Group", systemImage: "plus", action: addGroup)
                Button("Delete Group", systemImage: "minus") { isConfirmingDelete = true }
                    .disabled(selectedGroup == nil)
                Spacer()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .padding(Theme.Spacing.xs)
        }
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        if let group = selectedGroup {
            GroupEditorView(
                group: group,
                hotkey: catalog.entry(for: .command(.tile(.group(group.id)))),
                onChange: { transform in
                    configController.update { $0.groups.updateGroup(id: group.id, transform) }
                }
            )
            // A new identity per group resets the editor's name field and selection.
            .id(group.id)
        } else if groups.isEmpty {
            ContentUnavailableView {
                Label("No Groups", systemImage: "square.stack.3d.up")
            } description: {
                Text("Groups tile a fixed set of apps together, like your editor and its terminals.")
            } actions: {
                Button("Add Group", action: addGroup)
            }
        } else {
            ContentUnavailableView("Select a Group", systemImage: "sidebar.left")
        }
    }

    // MARK: Actions

    /// Adds a group and selects it, ready to be named.
    private func addGroup() {
        let id = AppGroup.ID()
        configController.update { $0.groups.addGroup(id: id) }
        selection = id
    }

    /// Deletes the selected group, and its stored shortcut, and clears the
    /// selection.
    ///
    /// Goes through the hotkey catalog rather than editing the config: a
    /// group that merely disappears from the config keeps its shortcut in
    /// case it comes back, so only ``HotkeyCatalog/deleteGroup(_:)`` erases
    /// it.
    private func deleteSelected() {
        guard let id = selection else { return }
        selection = nil
        catalog.deleteGroup(id)
    }
}

#Preview("Groups") {
    let configuration = ConfigController.preview(
        RutaConfig(groups: [
            AppGroup(
                name: "Coding",
                apps: [
                    AppIdentity(bundleID: "com.apple.dt.Xcode", name: "Xcode"),
                    AppIdentity(bundleID: "com.apple.Terminal", name: "Terminal"),
                ]),
            AppGroup(name: "Reading", apps: []),
        ]))
    GroupsSettingsView()
        .environment(\.configController, configuration)
        // Deleting goes through the catalog, so it must share the config.
        .environment(\.hotkeyCatalog, .preview(configuration))
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}

#Preview("Groups, empty") {
    let configuration = ConfigController.preview(RutaConfig(groups: []))
    GroupsSettingsView()
        .environment(\.configController, configuration)
        .environment(\.hotkeyCatalog, .preview(configuration))
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
