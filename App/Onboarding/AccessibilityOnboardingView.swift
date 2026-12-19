import SwiftUI

/// Explains why Ruta needs Accessibility permission and how to grant it.
///
/// It takes plain inputs and closures so it has no dependency on the
/// platform layer: the composition root passes in the live trust state and
/// the actions.
struct AccessibilityOnboardingView: View {
    /// Whether Ruta is already trusted by Accessibility.
    let isTrusted: Bool
    /// Asks macOS to show its permission prompt.
    let onRequestTrust: () -> Void
    /// Opens the Accessibility pane of System Settings.
    let onOpenSettings: () -> Void
    /// Dismisses the onboarding once the user is done.
    let onContinue: () -> Void

    /// The System Settings pane that lists apps with Accessibility access.
    static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            Text("Let Ruta move your windows")
                .font(Theme.Typography.title)
                .foregroundStyle(Theme.text)

            Text(
                "macOS only lets an app move other apps' windows after you allow it under Accessibility. Ruta uses it for that and nothing else: it doesn't read what's in your windows."
            )
            .font(Theme.Typography.body)
            .foregroundStyle(Theme.text)
            .fixedSize(horizontal: false, vertical: true)

            if isTrusted {
                grantedState
            } else {
                steps
            }

            HStack {
                Spacer()
                Button("Continue", action: onContinue)
                    .buttonStyle(.borderedProminent)
                    .disabled(!isTrusted)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(width: 480)
        .background(Theme.background)
        .tint(Theme.accent)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            step(1, "Click Open System Settings below.")
            step(2, "Find Ruta in the Accessibility list and switch it on.")
            step(3, "Come back here. Ruta notices on its own.")

            HStack(spacing: Theme.Spacing.xs) {
                Button("Open System Settings") {
                    onRequestTrust()
                    onOpenSettings()
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, Theme.Spacing.xs)
        }
        .padding(Theme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.standard))
    }

    private var grantedState: some View {
        Label("Accessibility is on. You're all set.", systemImage: "checkmark.circle.fill")
            .font(Theme.Typography.headline)
            .foregroundStyle(Theme.secondaryAccent)
            .padding(Theme.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.standard))
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
            Text("\(number)")
                .font(Theme.Typography.headline)
                .foregroundStyle(Theme.accent)
                .frame(width: Theme.Spacing.lg)
            Text(text)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.text)
        }
    }
}
