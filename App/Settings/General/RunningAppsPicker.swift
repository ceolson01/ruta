import RutaCore
import SwiftUI

/// A list of the apps running now, to choose one by clicking it.
///
/// The list is read once, when the picker appears: it's a snapshot for a
/// short interaction, so nothing needs to watch for apps launching. It's the
/// same list the Add Apps sheet starts with (``InstalledApps/running()``).
struct RunningAppsPicker: View {
    /// Bundle identifiers to leave out, such as apps already ignored.
    let excluding: Set<String>
    /// Called with the chosen app's bundle identifier.
    let onSelect: (String) -> Void

    @State private var apps: [AppIdentity] = []
    /// The listed apps' icons, looked up once each.
    @State private var icons = AppIconProvider()

    var body: some View {
        List(apps, id: \.bundleID) { app in
            Button {
                onSelect(app.bundleID)
            } label: {
                Label {
                    Text(app.name)
                } icon: {
                    AppIconView(icon: icons.icon(forBundleID: app.bundleID), size: 20)
                }
            }
            .buttonStyle(.plain)
        }
        .overlay {
            if apps.isEmpty {
                Text("No other apps are running.")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 260, height: 300)
        .onAppear { apps = InstalledApps.running().filter { !excluding.contains($0.bundleID) } }
    }
}

#Preview("Running apps") {
    RunningAppsPicker(excluding: []) { _ in }
}
