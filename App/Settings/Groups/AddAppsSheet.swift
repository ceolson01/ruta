import RutaCore
import SwiftUI

/// The sheet for adding apps to a group: running apps and installed apps in
/// one searchable, multi-select list.
///
/// Apps the group already has are left out, so nothing can be added twice.
struct AddAppsSheet: View {
    /// Apps already in the group, which the list hides.
    let existingBundleIDs: Set<String>
    /// Called with the chosen apps, in the list's order, when "Add" is pressed.
    let onAdd: ([AppIdentity]) -> Void

    @Environment(\.dismiss) private var dismiss
    /// Nil until the folders have been read.
    @State private var apps: [InstalledApp]?
    @State private var searchText = ""
    @State private var selection = Set<InstalledApp.ID>()

    /// The apps matching the search that the group doesn't have yet.
    private var visibleApps: [InstalledApp] {
        let available = (apps ?? []).filter { !existingBundleIDs.contains($0.id) }
        guard !searchText.isEmpty else { return available }
        return available.filter { $0.identity.name.localizedStandardContains(searchText) }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search apps", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .padding(Theme.Spacing.sm)

            content

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Add \(selection.count) App\(selection.count == 1 ? "" : "s")") {
                    let chosen = visibleApps.filter { selection.contains($0.id) }
                    onAdd(chosen.map(\.identity))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selection.isEmpty)
            }
            .padding(Theme.Spacing.sm)
        }
        .frame(width: 380, height: 440)
        .task { await load() }
    }

    @ViewBuilder
    private var content: some View {
        if apps == nil {
            ProgressView().frame(maxHeight: .infinity)
        } else if visibleApps.isEmpty {
            ContentUnavailableView(
                searchText.isEmpty ? "No More Apps" : "No Results",
                systemImage: "app.dashed",
                description: Text(
                    searchText.isEmpty
                        ? "Every app Ruta found is already in this group."
                        : "No app matches \u{201C}\(searchText)\u{201D}."))
        } else {
            List(visibleApps, selection: $selection) { app in
                Label {
                    Text(app.identity.name)
                } icon: {
                    AppIconView(url: app.url)
                }
            }
        }
    }

    /// Reads the app list once, when the sheet opens.
    private func load() async {
        apps = await InstalledApps.discover()
    }
}

#Preview("Add apps") {
    AddAppsSheet(existingBundleIDs: ["com.apple.Terminal"]) { _ in }
}
