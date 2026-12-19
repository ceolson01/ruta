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
                SnapZoneDiagram(enabledZones: configController.config.snap.snapAreas.enabledZones, onToggle: setZone)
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

    /// Turns one zone on or off, changing only that zone, so the change is
    /// right even when the config makes it again on top of the file (see
    /// ``SnapZoneDiagram``).
    private func setZone(_ zone: SnapZone, isEnabled: Bool) {
        configController.update { config in
            if isEnabled {
                config.snap.snapAreas.enabledZones.insert(zone)
            } else {
                config.snap.snapAreas.enabledZones.remove(zone)
            }
        }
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
