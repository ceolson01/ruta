import AppKit
import RutaCore
import RutaFeatures
import SwiftUI

/// The content of the onboarding window: ``AccessibilityOnboardingView``
/// connected to the live access level and the real actions.
///
/// It follows ``AccessibilityStatus`` from the environment, so the copy and
/// the buttons change the moment the user flips the switch in System
/// Settings.
struct OnboardingWindow: View {
    /// The ID of the `Window` scene that shows this view.
    static let sceneID = "onboarding"

    @Environment(\.accessibilityStatus) private var status
    @Environment(\.openURL) private var openURL
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        AccessibilityOnboardingView(
            access: status.access,
            onRequestAccess: { status.requestAccess() },
            onOpenPrivacySettings: {
                if let url = AccessibilityOnboardingView.privacySettingsURL {
                    openURL(url)
                }
            },
            onContinue: { dismissWindow(id: Self.sceneID) }
        )
        // Shown at launch, Ruta isn't active yet, so the window would open
        // behind the frontmost app's windows.
        .onAppear { NSApp.activate() }
    }
}

#Preview("No access") {
    OnboardingWindow()
        .environment(\.accessibilityStatus, .preview(.none))
}

#Preview("Some apps") {
    OnboardingWindow()
        .environment(\.accessibilityStatus, .preview(.someApps))
}
