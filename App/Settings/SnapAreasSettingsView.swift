import AppKit
import RutaCore
import RutaFeatures
import SwiftUI

/// The Snap Areas tab: drag-to-snap on or off, whether a snapped or tiled
/// window gets its own size back when it's dragged away, and which screen
/// edges and corners snap a window dropped there.
///
/// While macOS's own tiling would act on the same drags, a notice says
/// which switches to turn off (see ``SystemTilingNotice``). macOS's switches
/// are read when the tab appears and whenever Ruta becomes the active app
/// again, which is how the user comes back from System Settings. VoiceOver
/// hears each change to the notice.
struct SnapAreasSettingsView: View {
    @Environment(ConfigController.self) private var configController
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var systemTiling = SystemTilingCheck()

    var body: some View {
        let snapAreas = configController.config.snap.snapAreas
        let systemTilingStage = systemTiling.stage(for: snapAreas)
        Form {
            Section {
                Toggle(
                    "Snap windows dragged to screen edges", isOn: configController.binding(\.snap.snapAreas.isEnabled))
                // Ruta only sees a window being dragged while Snap Areas is
                // on, so this does nothing while it's off.
                Toggle(
                    "Restore size when dragged away",
                    isOn: configController.binding(\.snap.snapAreas.restoresSizeWhenDraggedAway)
                )
                .disabled(!snapAreas.isEnabled)
            } footer: {
                Text(
                    """
                    Drag a window to an edge or corner and release it to snap it into place. \
                    Drag a snapped or tiled window away and it gets its own size back.
                    """)
            }

            if let systemTilingStage {
                Section {
                    SystemTilingNotice(stage: systemTilingStage, openDesktopAndDock: openDesktopAndDock)
                }
            }

            Section {
                SnapZoneDiagram(enabledZones: configController.config.snap.snapAreas.enabledZones, onToggle: setZone)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Theme.Spacing.xs)
                    .disabled(!snapAreas.isEnabled)
            } header: {
                Text("Zones")
            } footer: {
                Text("The diagram is your screen. Turn a zone off to treat that part of the edge like any other.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .animation(reduceMotion ? nil : .smooth, value: systemTilingStage)
        .announcesSystemTilingNotice(systemTilingStage, hasRead: systemTiling.hasRead)
        .onAppear(perform: readSystemTiling)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            readSystemTiling()
        }
    }

    /// Reads which of macOS's own tiling switches are on.
    private func readSystemTiling() {
        systemTiling.update(enabled: SystemTilingPreferences.enabledSettings())
    }

    /// Opens Desktop & Dock, noting what clashes now, so the notice can say
    /// how it went when the user comes back.
    private func openDesktopAndDock() {
        guard let url = SystemTilingPreferences.desktopAndDockURL else { return }
        systemTiling.openingSystemSettings(for: configController.config.snap.snapAreas)
        openURL(url)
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
        .previewEnvironment()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}

#Preview("Snap Areas, off") {
    SnapAreasSettingsView()
        .previewEnvironment(config: RutaConfig(snap: SnapOptions(snapAreas: SnapAreaOptions(isEnabled: false))))
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
