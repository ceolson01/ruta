import RutaCore
import SwiftUI

/// Asks for Accessibility access in as few words as possible, with one next
/// step for each state the permission can be in.
///
/// macOS 27.3 lets people allow Accessibility per app, so "trusted or not" is
/// not enough: `access` has three states, each with its own line and action.
/// The view takes plain inputs and closures, so it has no dependency on the
/// platform layer; ``OnboardingWindow`` connects the live state.
struct AccessibilityOnboardingView: View {
    /// How much Accessibility access Ruta has right now.
    let access: AccessibilityAccess
    /// Sends the user to the switch in System Settings.
    let onAllow: () -> Void
    /// Closes the window.
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(access == .allApps ? Theme.secondaryAccent : Theme.accent)
                .padding(.bottom, Theme.Spacing.xs)

            Text(headline)
                .font(Theme.Typography.title)
                .foregroundStyle(Theme.text)

            Text(line)
                .font(Theme.Typography.body)
                .foregroundStyle(.secondary)

            actions
                .padding(.top, Theme.Spacing.lg)
        }
        .padding(Theme.Spacing.xl)
        .frame(width: 400, alignment: .leading)
        .background(Theme.background)
        .tint(Theme.accent)
    }

    // MARK: Copy

    private var symbol: String {
        switch access {
        case .none: "lock"
        case .someApps: "lock.open"
        case .allApps: "checkmark.circle"
        }
    }

    private var headline: String {
        switch access {
        case .none: "Let Ruta arrange your windows"
        case .someApps: "Let Ruta arrange every window"
        case .allApps: "Ruta is ready"
        }
    }

    private var line: String {
        switch access {
        case .none: "Turn it on in Privacy & Security › Accessibility."
        case .someApps: "Allow all apps in Privacy & Security › Accessibility."
        case .allApps: "Find it in the menu bar."
        }
    }

    // MARK: Actions

    /// One primary action per state; "Not Now" only where Ruta already works.
    @ViewBuilder
    private var actions: some View {
        HStack {
            Spacer()
            switch access {
            case .none:
                Button("Open System Settings", action: onAllow)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            case .someApps:
                Button("Not Now", action: onDone)
                    .keyboardShortcut(.cancelAction)
                Button("Open System Settings", action: onAllow)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            case .allApps:
                Button("Done", action: onDone)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

#Preview("No access") {
    AccessibilityOnboardingView(access: .none, onAllow: {}, onDone: {})
}

#Preview("Some apps") {
    AccessibilityOnboardingView(access: .someApps, onAllow: {}, onDone: {})
}

#Preview("All apps, dark") {
    AccessibilityOnboardingView(access: .allApps, onAllow: {}, onDone: {})
        .preferredColorScheme(.dark)
}
