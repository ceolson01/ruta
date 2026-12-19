import RutaCore
import RutaFeatures
import SwiftUI

/// The Snap Areas tab: drag-to-snap on or off, and which screen edges and
/// corners snap a window dropped there.
struct SnapAreasSettingsView: View {
    @Environment(\.configController) private var configController

    var body: some View {
        let isEnabled = configController.config.snap.snapAreas.isEnabled
        Form {
            Section {
                Toggle(
                    "Snap windows dragged to screen edges", isOn: configController.binding(\.snap.snapAreas.isEnabled))
            } footer: {
                Text("Drag a window to an edge or corner and release it to snap it into place.")
            }

            Section {
                SnapZoneDiagram(enabledZones: configController.binding(\.snap.snapAreas.enabledZones))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Theme.Spacing.xs)
                    .disabled(!isEnabled)
            } header: {
                Text("Zones")
            } footer: {
                Text("The diagram is your screen. Turn a zone off to treat that part of the edge like any other.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }
}

#Preview("Snap Areas") {
    SnapAreasSettingsView()
        .environment(\.configController, .preview())
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}

#Preview("Snap Areas, off") {
    SnapAreasSettingsView()
        .environment(
            \.configController,
            .preview(RutaConfig(snap: SnapOptions(snapAreas: SnapAreaOptions(isEnabled: false))))
        )
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
