import RutaCore
import RutaFeatures
import SwiftUI

/// The General tab: menu bar icon, gaps and ignored apps.
///
/// Launch at login is not here yet; it arrives with the system login-item
/// support.
struct GeneralSettingsView: View {
    @Environment(\.configController) private var configController

    var body: some View {
        Form {
            Section {
                Toggle("Show menu bar icon", isOn: configController.binding(\.general.showMenuBarIcon))
            } header: {
                Text("Menu Bar")
            } footer: {
                Text("With the icon hidden, open Ruta again from Finder or Spotlight to bring up Settings.")
            }

            Section {
                PointsStepper(title: "Between windows", value: innerGap, range: RutaConfig.Limits.gap)
                PointsStepper(title: "At screen edges", value: screenEdgeGap, range: RutaConfig.Limits.gap)
            } header: {
                Text("Gaps")
            } footer: {
                Text("Space left around tiled and snapped windows.")
            }

            IgnoredAppsSection()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var innerGap: Binding<CGFloat> {
        configController.binding(\.gaps.inner)
    }

    /// One value for all four edges. A hand-edited config can set them
    /// separately; the stepper then shows the top edge and, once changed,
    /// makes all four equal.
    private var screenEdgeGap: Binding<CGFloat> {
        Binding(
            get: { configController.config.gaps.screenEdge.top },
            set: { gap in configController.update { $0.gaps.screenEdge = EdgeInsets(all: gap) } })
    }
}

#Preview("General") {
    GeneralSettingsView()
        .environment(\.configController, .preview(RutaConfig(ignoredBundleIDs: ["com.apple.finder"])))
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
