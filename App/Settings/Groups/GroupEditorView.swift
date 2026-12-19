import RutaCore
import SwiftUI

/// The editor for one group: its name, its hotkey and its apps in tiling order.
///
/// Every change goes straight to the config through `onChange`, so there is
/// no Save button.
struct GroupEditorView: View {
    /// The group being edited.
    let group: AppGroup
    /// The group's hotkey entry, or nil in the moment between creating a group
    /// and the hotkey catalog learning about it.
    let hotkey: HotkeyEntry?
    /// Applies a change to the stored group.
    ///
    /// The change is escaping because it ends up in
    /// `ConfigController.update(_:)`, which keeps a change made before the
    /// config file has loaded and makes it again on top of the loaded file.
    let onChange: (@escaping (inout AppGroup) -> Void) -> Void

    /// What the name field shows. It is a copy because the config trims names,
    /// which would swallow the space typed between two words if the field read
    /// the stored value back on every keystroke.
    @State private var nameDraft: String
    @State private var selectedApps = Set<String>()
    @State private var isAddingApps = false
    /// The icons of the group's apps, looked up once each.
    @State private var icons = AppIconProvider()

    /// An editor starting from `group`'s current name.
    init(
        group: AppGroup, hotkey: HotkeyEntry?,
        onChange: @escaping (@escaping (inout AppGroup) -> Void) -> Void
    ) {
        self.group = group
        self.hotkey = hotkey
        self.onChange = onChange
        _nameDraft = State(initialValue: group.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Form {
                TextField("Name", text: $nameDraft)
                    .onChange(of: nameDraft) { _, draft in
                        guard draftDiffersFromStoredName(draft) else { return }
                        onChange { $0.name = draft }
                    }
                    // The stored name can change without the field: a hand
                    // edit of the config file, say. The draft would then
                    // still show the old name, and the next keystroke would
                    // write it back over the new one.
                    .onChange(of: group.name) { _, storedName in
                        if draftDiffersFromStoredName(nameDraft) {
                            nameDraft = storedName
                        }
                    }
                if let hotkey {
                    LabeledContent("Shortcut") {
                        HotkeyRecorder(entry: hotkey)
                    }
                }
            }
            .formStyle(.columns)

            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text("Apps")
                    .font(Theme.Typography.headline)
                Text("Windows are tiled in this order. Drag to reorder.")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
                appList
                HStack {
                    Button("Add Apps\u{2026}", systemImage: "plus") { isAddingApps = true }
                    Button("Remove", systemImage: "minus") { removeSelected() }
                        .disabled(selectedApps.isEmpty)
                }
            }
        }
        .padding(Theme.Spacing.md)
        .sheet(isPresented: $isAddingApps) {
            AddAppsSheet(existingBundleIDs: Set(group.apps.map(\.bundleID))) { added in
                onChange { $0.addApps(added) }
            }
        }
    }

    @ViewBuilder
    private var appList: some View {
        if group.apps.isEmpty {
            ContentUnavailableView(
                "No Apps Yet", systemImage: "square.grid.2x2",
                description: Text("Add the apps this group should tile together."))
        } else {
            List(selection: $selectedApps) {
                ForEach(group.apps, id: \.bundleID) { app in
                    Label {
                        Text(app.name)
                    } icon: {
                        AppIconView(icon: icons.icon(forBundleID: app.bundleID))
                    }
                }
                .onMove { source, destination in
                    onChange { $0.moveApps(from: source, to: destination) }
                }
                .onDelete { offsets in
                    let ids = Set(offsets.map { group.apps[$0].bundleID })
                    onChange { $0.removeApps(withBundleIDs: ids) }
                }
            }
            .onDeleteCommand { removeSelected() }
        }
    }

    /// Whether `draft` says something other than the stored name.
    ///
    /// The config stores names trimmed (``AppGroup/cleanedName(_:)``), so a
    /// draft that differs only by surrounding spaces, such as one ending in
    /// the space typed before the next word, says the same thing: writing it
    /// would change nothing, and replacing it would swallow the space.
    private func draftDiffersFromStoredName(_ draft: String) -> Bool {
        AppGroup.cleanedName(draft) != group.name
    }

    /// Removes the apps selected in the list.
    private func removeSelected() {
        let ids = selectedApps
        selectedApps = []
        onChange { $0.removeApps(withBundleIDs: ids) }
    }
}

#Preview("Group editor") {
    GroupEditorView(
        group: .previewEditor, hotkey: nil, onChange: { _ in }
    )
    .frame(width: 380, height: 420)
    .background(Theme.background)
    .previewEnvironment()
}

private extension AppGroup {
    /// A sample group for the editor preview.
    static let previewEditor = AppGroup(
        name: "Coding",
        apps: [
            AppIdentity(bundleID: "com.apple.dt.Xcode", name: "Xcode"),
            AppIdentity(bundleID: "com.apple.Terminal", name: "Terminal"),
        ])
}
