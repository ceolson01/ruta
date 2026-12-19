import SwiftUI

/// The Tiling tab: how the smart grid lays windows out.
struct TilingSettingsView: View {
    var body: some View {
        SettingsPlaceholderPane(
            title: "Tiling",
            summary: "Control how the smart grid arranges many windows at once.",
            upcoming: [
                "What to do with a leftover cell",
                "Gaps between windows and screen edges",
                "Whether the focused window gets more room",
            ])
    }
}

#Preview("Tiling") {
    TilingSettingsView()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
