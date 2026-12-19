import RutaCore
import SwiftUI

/// Explains why Ruta needs Accessibility permission and offers one clear next
/// step for each state the permission can be in.
///
/// macOS 27.3 lets people allow Accessibility per app, so "trusted or not" is
/// not enough: `access` has three states and each gets its own copy and its
/// own primary action. The view takes plain inputs and closures so it has no
/// dependency on the platform layer. The composition root passes in the live
/// state and the actions.
struct AccessibilityOnboardingView: View {
    /// How much Accessibility access Ruta has right now.
    let access: AccessibilityAccess
    /// Shows the system's permission prompt.
    ///
    /// That prompt already links to System Settings and lists Ruta, so the
    /// primary buttons call only this and never open Settings as well. Two
    /// competing windows would confuse the user.
    let onRequestAccess: () -> Void
    /// Opens the Accessibility pane of System Settings, for people who
    /// dismissed the system prompt and want to find the switch themselves.
    let onOpenPrivacySettings: () -> Void
    /// Dismisses the onboarding once the user is done.
    let onContinue: () -> Void

    /// The System Settings pane that lists apps with Accessibility access.
    ///
    /// The composition root opens this URL when `onOpenPrivacySettings` runs.
    static let privacySettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            Text(headline)
                .font(Theme.Typography.title)
                .foregroundStyle(Theme.text)

            Text(explanation)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)

            statusCard

            actions
        }
        .padding(Theme.Spacing.xl)
        .frame(width: 480)
        .background(Theme.background)
        .tint(Theme.accent)
    }

    // MARK: Copy

    private var headline: String {
        switch access {
        case .none: "Let Ruta move your windows"
        case .someApps: "Ruta can reach only some apps"
        case .allApps: "You're all set"
        }
    }

    private var explanation: String {
        switch access {
        case .none:
            "macOS only lets an app move other apps' windows after you allow it under Accessibility. Ruta uses it for that and nothing else: it doesn't read what's in your windows."
        case .someApps:
            "Ruta can only arrange windows of the apps you allowed. Windows of other apps are skipped. Allow Ruta for all apps if you want it to tile everything."
        case .allApps:
            "Ruta can arrange the windows of every app. You can change this any time in System Settings."
        }
    }

    // MARK: Parts

    /// A card that shows the current state at a glance.
    private var statusCard: some View {
        Label(statusTitle, systemImage: statusSymbol)
            .font(Theme.Typography.headline)
            .foregroundStyle(access == .allApps ? Theme.secondaryAccent : Theme.text)
            .padding(Theme.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.standard))
    }

    private var statusTitle: String {
        switch access {
        case .none: "Accessibility is off"
        case .someApps: "Accessibility is on for some apps"
        case .allApps: "Accessibility is on for all apps"
        }
    }

    private var statusSymbol: String {
        switch access {
        case .none: "lock.fill"
        case .someApps: "checkmark.circle"
        case .allApps: "checkmark.circle.fill"
        }
    }

    /// One primary action per state, plus an optional quiet secondary one.
    @ViewBuilder
    private var actions: some View {
        HStack {
            switch access {
            case .none:
                Button("Open Privacy Settings", action: onOpenPrivacySettings)
                    .buttonStyle(.link)
                Spacer()
                Button("Allow Access", action: onRequestAccess)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            case .someApps:
                Button("Continue Anyway", action: onContinue)
                    .buttonStyle(.bordered)
                Spacer()
                Button("Allow for All Apps", action: onRequestAccess)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            case .allApps:
                Spacer()
                Button("Continue", action: onContinue)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

#Preview("No access") {
    AccessibilityOnboardingView(
        access: .none, onRequestAccess: {}, onOpenPrivacySettings: {}, onContinue: {})
}

#Preview("Some apps") {
    AccessibilityOnboardingView(
        access: .someApps, onRequestAccess: {}, onOpenPrivacySettings: {}, onContinue: {})
}

#Preview("All apps, dark") {
    AccessibilityOnboardingView(
        access: .allApps, onRequestAccess: {}, onOpenPrivacySettings: {}, onContinue: {}
    )
    .preferredColorScheme(.dark)
}
