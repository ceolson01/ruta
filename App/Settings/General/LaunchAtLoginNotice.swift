import RutaCore
import RutaFeatures
import SwiftUI

/// The line under "Open at login" when the switch alone doesn't tell the
/// whole story: macOS wants the user's OK in System Settings, the change
/// the user asked for didn't happen, or the user is back from Login Items
/// and the line says how that went. On and off need no line: the switch
/// says those.
///
/// Settings and onboarding both show it. Each sets the font, the button
/// style and where the button goes to suit its layout.
struct LaunchAtLoginNotice: View {
    /// Where the "Open Login Items" button goes.
    enum ButtonPlacement {
        /// At the row's trailing edge, as in a settings form.
        case trailingEdge
        /// Right after the line, as in a window of text, so it reads as part
        /// of it.
        case afterLine
    }

    /// The setting's state. ``LaunchAtLogin/State/on`` and
    /// ``LaunchAtLogin/State/off`` show nothing.
    let state: LaunchAtLogin.State
    /// The name to use in the line ("Ruta Dev" in Debug builds): that's the
    /// name Login Items shows.
    let appName: String
    /// Opens System Settings at Login Items & Extensions.
    let onOpenLoginItems: () -> Void
    /// Where the "Open Login Items" button goes, when there is one.
    var buttonPlacement = ButtonPlacement.trailingEdge

    var body: some View {
        if let message = Self.message(for: state, appName: appName) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                Image(systemName: symbol)
                    .foregroundStyle(state == .allowed ? Theme.secondaryAccent : Theme.caution)
                    .accessibilityHidden(true)
                Text(message)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if buttonPlacement == .trailingEdge {
                    Spacer(minLength: Theme.Spacing.sm)
                }
                if Self.asksForApproval(state) {
                    Button("Open Login Items", action: onOpenLoginItems)
                }
            }
        }
    }

    /// What to say for `state`, or nil when the switch says it all.
    ///
    /// Approval lines name the pane as System Settings does and the app as
    /// Login Items lists it: Ruta and Ruta Dev can both be there, and
    /// allowing the other one is the easy mistake. A failed "on" says why
    /// when the reason is clear (an unsigned build); otherwise it says what
    /// didn't happen.
    static func message(for state: LaunchAtLogin.State, appName: String) -> String? {
        switch state {
        case .on, .off:
            nil
        case .needsApproval:
            "Allow \(appName) in Login Items & Extensions."
        case .stillNeedsApproval:
            "\(appName) still isn't allowed in Login Items & Extensions."
        case .allowed:
            "All set. \(appName) opens at login."
        case .failed(let failure) where failure.wasTurningOn:
            failure.error == .invalidSignature
                ? "macOS won't open an unsigned build at login."
                : "macOS couldn't add \(appName) to Login Items."
        case .failed:
            "macOS couldn't remove \(appName) from Login Items."
        }
    }

    /// Whether `state` waits on the user in Login Items, so the line offers
    /// the button that goes there.
    static func asksForApproval(_ state: LaunchAtLogin.State) -> Bool {
        state == .needsApproval || state == .stillNeedsApproval
    }

    /// A check, in the success colour, once the user has allowed Ruta. An
    /// exclamation mark for a step to take and a cross for a change that
    /// didn't happen, both in ochre rather than an error red: Ruta works
    /// either way, only not at login.
    private var symbol: String {
        if state == .allowed { return "checkmark.circle.fill" }
        return Self.asksForApproval(state) ? "exclamationmark.circle.fill" : "xmark.circle.fill"
    }
}

extension View {
    /// Has VoiceOver read out a new ``LaunchAtLoginNotice`` line as it
    /// appears. It shows up under the switch the user has just used, not
    /// where VoiceOver's focus is, and would otherwise go unheard.
    func announcesLaunchAtLoginNotice(for state: LaunchAtLogin.State, appName: String) -> some View {
        onChange(of: state) { _, state in
            guard let message = LaunchAtLoginNotice.message(for: state, appName: appName) else { return }
            AccessibilityNotification.Announcement(message).post()
        }
    }
}

#Preview("Needs approval") {
    VStack(alignment: .leading) {
        LaunchAtLoginNotice(state: .needsApproval, appName: "Ruta", onOpenLoginItems: {})
        LaunchAtLoginNotice(state: .stillNeedsApproval, appName: "Ruta Dev", onOpenLoginItems: {})
        LaunchAtLoginNotice(state: .allowed, appName: "Ruta Dev", onOpenLoginItems: {})
    }
    .padding()
    .frame(width: Theme.settingsWidth)
}

#Preview("Failed") {
    VStack(alignment: .leading) {
        LaunchAtLoginNotice(
            state: .failed(LaunchAtLogin.Failure(wasTurningOn: true, error: .invalidSignature)), appName: "Ruta",
            onOpenLoginItems: {})
        LaunchAtLoginNotice(
            state: .failed(LaunchAtLogin.Failure(wasTurningOn: true, error: .failed(code: 7))), appName: "Ruta",
            onOpenLoginItems: {})
        LaunchAtLoginNotice(
            state: .failed(LaunchAtLogin.Failure(wasTurningOn: false, error: .failed(code: 7))), appName: "Ruta",
            onOpenLoginItems: {})
    }
    .padding()
    .frame(width: Theme.settingsWidth)
}
