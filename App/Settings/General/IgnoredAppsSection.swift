import AppKit
import RutaCore
import RutaFeatures
import SwiftUI

/// The "Ignored Apps" section: apps whose windows Ruta never moves.
///
/// Edits the config's `ignoredBundleIDs`. Apps are added from the apps that
/// are running now, because a bundle identifier isn't something to type.
struct IgnoredAppsSection: View {
    @Environment(\.configController) private var configController
    /// Whether the list of running apps is showing.
    @State private var isPickingApp = false
    /// The ignored apps' names and icons, looked up once each.
    @State private var icons = AppIconProvider()

    var body: some View {
        Section {
            if configController.config.ignoredBundleIDs.isEmpty {
                Text("No apps are ignored.")
                    .foregroundStyle(.secondary)
            }
            ForEach(configController.config.ignoredBundleIDs, id: \.self) { bundleID in
                IgnoredAppRow(
                    bundleID: bundleID, name: icons.name(forBundleID: bundleID),
                    icon: icons.icon(forBundleID: bundleID)
                ) { remove(bundleID) }
            }
            Button("Add App…", systemImage: "plus") { isPickingApp = true }
                .popover(isPresented: $isPickingApp, arrowEdge: .bottom) {
                    RunningAppsPicker(excluding: Set(configController.config.ignoredBundleIDs)) { app in
                        add(app)
                        isPickingApp = false
                    }
                }
        } header: {
            Text("Ignored Apps")
        } footer: {
            Text("Ruta never moves or resizes the windows of these apps.")
        }
    }

    private func add(_ bundleID: String) {
        configController.update { config in
            guard !config.ignoredBundleIDs.contains(bundleID) else { return }
            config.ignoredBundleIDs.append(bundleID)
        }
    }

    private func remove(_ bundleID: String) {
        configController.update { $0.ignoredBundleIDs.removeAll { $0 == bundleID } }
    }
}

/// One ignored app: icon, name (or just the bundle ID when the app isn't
/// installed) and a remove button.
///
/// The config stores only bundle IDs for ignored apps, since a name can be
/// localized or change, so the section looks the name up and hands it in.
private struct IgnoredAppRow: View {
    let bundleID: String
    /// The installed app's name, or nil when it isn't installed.
    let name: String?
    let icon: NSImage
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            AppIconView(icon: icon)
            VStack(alignment: .leading) {
                Text(name ?? bundleID)
                if name != nil {
                    Text(bundleID)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Remove", systemImage: "minus.circle", action: onRemove)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Stop ignoring \(name ?? bundleID)")
        }
    }
}

#Preview("Ignored apps") {
    Form {
        IgnoredAppsSection()
    }
    .formStyle(.grouped)
    .environment(
        \.configController,
        .preview(RutaConfig(ignoredBundleIDs: ["com.apple.finder", "com.example.NotInstalled"]))
    )
    .frame(width: Theme.settingsWidth, height: 360)
}
