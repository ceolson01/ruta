import SwiftUI

/// The Snap Areas tab: drag-to-snap zones at the screen edges.
struct SnapAreasSettingsView: View {
    var body: some View {
        SettingsPlaceholderPane(
            title: "Snap Areas",
            summary: "Drag a window to a screen edge or corner and it snaps into place.",
            upcoming: [
                "Turn drag-to-snap on or off",
                "Choose which edges and corners snap",
                "Adjust how close to the edge you must drag",
            ])
    }
}

#Preview("Snap Areas") {
    SnapAreasSettingsView()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
