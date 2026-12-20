import RutaCore
import RutaFeatures
import SwiftUI

/// The line under "Open at login" when the switch alone doesn't tell the
/// whole story: macOS wants the user's OK in System Settings, or the change
/// the user asked for didn't happen. On and off need no line: the switch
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

    /// The setting's state. Only ``LaunchAtLogin/State/needsApproval`` and
    /// ``LaunchAtLogin/State/failed(_:)`` show anything.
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
                    .foregroundStyle(Theme.caution)
                    .accessibilityHidden(true)
                Text(message)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if buttonPlacement == .trailingEdge {
                    Spacer(minLength: Theme.Spacing.sm)
                }
                if state == .needsApproval {
                    Button("Open Login Items", action: onOpenLoginItems)
                }
            }
        }
    }

    /// What to say for `state`, or nil when the switch says it all.
    ///
    /// A failed "on" says why when the reason is clear (an unsigned build);
    /// otherwise it says what didn't happen.
    static func message(for state: LaunchAtLogin.State, appName: String) -> String? {
        switch state {
        case .on, .off:
            nil
        case .needsApproval:
            "macOS needs your OK in Login Items."
        case .failed(let failure) where failure.wasTurningOn:
            failure.error == .invalidSignature
                ? "macOS won't open an unsigned build at login."
                : "macOS couldn't add \(appName) to Login Items."
        case .failed:
            "macOS couldn't remove \(appName) from Login Items."
        }
    }

    /// An exclamation mark for a step to take, a cross for a change that
    /// didn't happen. Both in ochre rather than an error red: Ruta works
    /// either way, only not at login.
    private var symbol: String {
        state == .needsApproval ? "exclamationmark.circle.fill" : "xmark.circle.fill"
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
    LaunchAtLoginNotice(state: .needsApproval, appName: "Ruta", onOpenLoginItems: {})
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
