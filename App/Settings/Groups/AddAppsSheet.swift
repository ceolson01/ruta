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
    @State private var apps: [AppIdentity]?
    @State private var searchText = ""
    /// The bundle identifiers of the selected apps. A search can hide some of
    /// them without unselecting them.
    @State private var selection = Set<String>()
    /// The icons of the listed apps, looked up once each.
    @State private var icons = AppIconProvider()

    /// The apps the group doesn't have yet, in the list's order.
    private var availableApps: [AppIdentity] {
        (apps ?? []).filter { !existingBundleIDs.contains($0.bundleID) }
    }

    /// The available apps matching the search.
    private var visibleApps: [AppIdentity] {
        guard !searchText.isEmpty else { return availableApps }
        return availableApps.filter { $0.name.localizedStandardContains(searchText) }
    }

    /// The apps "Add" adds: every selected app, including any the search
    /// hides right now, so the button's count and what it adds always agree.
    private var chosenApps: [AppIdentity] {
        availableApps.filter { selection.contains($0.bundleID) }
    }

    var body: some View {
        let chosen = chosenApps
        VStack(spacing: 0) {
            TextField("Search apps", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .padding(Theme.Spacing.sm)

            content

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Add \(chosen.count) App\(chosen.count == 1 ? "" : "s")") {
                    onAdd(chosen)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(chosen.isEmpty)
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
            List(visibleApps, id: \.bundleID, selection: $selection) { app in
                Label {
                    Text(app.name)
                } icon: {
                    AppIconView(icon: icons.icon(forBundleID: app.bundleID))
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
