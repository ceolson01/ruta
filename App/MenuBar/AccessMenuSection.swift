import RutaCore
import RutaFeatures
import SwiftUI

/// The menu's first item when Ruta lacks Accessibility access: it opens the
/// onboarding window, which explains how to grant it.
///
/// Shows nothing when Ruta can control every app. The status is observable,
/// so the item disappears the moment access is granted.
struct AccessMenuSection: View {
    @Environment(\.accessibilityStatus) private var accessibilityStatus
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        switch accessibilityStatus.access {
        case .none:
            Button("Allow Accessibility Access…", systemImage: "exclamationmark.triangle", action: showOnboarding)
            Divider()
        case .someApps:
            // Quieter wording: Ruta works, just not everywhere.
            Button("Ruta can control some apps only", systemImage: "info.circle", action: showOnboarding)
            Divider()
        case .allApps:
            EmptyView()
        }
    }

    /// Opens onboarding. `openWindow` only brings it to the front for an
    /// active app, and Ruta is an agent app, so activate it too.
    private func showOnboarding() {
        openWindow(id: OnboardingWindow.sceneID)
        NSApp.activate()
    }
}

#Preview("No access") {
    AccessMenuSection().environment(\.accessibilityStatus, .preview(.none)).padding()
}

#Preview("Some apps") {
    AccessMenuSection().environment(\.accessibilityStatus, .preview(.someApps)).padding()
}

#Preview("All apps (nothing shown)") {
    AccessMenuSection().environment(\.accessibilityStatus, .preview(.allApps)).padding()
}
