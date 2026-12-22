import RutaCore
import RutaFeatures
import SwiftUI

/// The update line in the About tab: a button to check, then how it went,
/// and the new version to install when there is one.
///
/// Takes plain values rather than the ``SoftwareUpdate`` model, so previews
/// can show every state.
struct UpdateStatusView: View {
    /// How far the update has come.
    let state: SoftwareUpdate.State
    /// Looks for a newer version.
    let onCheck: () -> Void
    /// Installs the version found and opens Ruta again.
    let onInstall: () -> Void

    var body: some View {
        VStack(spacing: Theme.Spacing.xs) {
            if let message = Self.message(for: state) {
                HStack(spacing: Theme.Spacing.xs) {
                    if isWorking {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityHidden(true)
                    }
                    Text(message)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            buttons
        }
        .font(Theme.Typography.body)
        .onChange(of: state) { _, state in
            // Checking starts from the menu too, where VoiceOver's focus is
            // nowhere near this line.
            guard let message = Self.message(for: state) else { return }
            AccessibilityNotification.Announcement(message).post()
        }
    }

    @ViewBuilder private var buttons: some View {
        switch state {
        case .idle:
            Button("Check for Updates", action: onCheck)
        // A newer macOS is the only way past the last one, so trying again
        // wouldn't help.
        case .checking, .installing, .upToDate, .failed(.needsNewerSystem):
            EmptyView()
        case .available(let release):
            HStack(spacing: Theme.Spacing.sm) {
                Button("Install and Reopen", action: onInstall)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accentFill)
                Link("What's New", destination: release.notesURL)
            }
        case .failed:
            Button("Try Again", action: onCheck)
        }
    }

    private var isWorking: Bool {
        switch state {
        case .checking, .installing: true
        case .idle, .upToDate, .available, .failed: false
        }
    }

    /// What to say for `state`, or nil when the button says it all.
    static func message(for state: SoftwareUpdate.State) -> String? {
        switch state {
        case .idle: nil
        case .checking: "Checking…"
        case .upToDate: "You have the latest version."
        case .available(let release): "Ruta \(release.version) is available."
        case .installing(let release): "Installing Ruta \(release.version)…"
        case .failed(let error): message(for: error)
        }
    }

    /// What went wrong and, where there's something to do about it, what.
    private static func message(for error: UpdateError) -> String {
        switch error {
        case .unreachable: "Ruta couldn't reach GitHub. Check your connection."
        case .unexpectedAnswer: "GitHub didn't have an answer. Try again later."
        case .damagedDownload: "The download was damaged."
        case .untrustedDownload: "The download isn't signed like this copy of Ruta, so it wasn't installed."
        case .needsNewerSystem(let version): "The new version needs macOS \(version) or later."
        case .cannotReplace: "Ruta couldn't replace itself. Make sure it's in Applications."
        }
    }
}

#Preview("Every state") {
    let release = PreviewUpdates.release
    let states: [SoftwareUpdate.State] = [
        .idle, .checking, .upToDate, .available(release), .installing(release), .failed(.unreachable),
        .failed(.unexpectedAnswer), .failed(.damagedDownload), .failed(.untrustedDownload),
        .failed(.needsNewerSystem("28.0")), .failed(.cannotReplace),
    ]
    VStack(spacing: Theme.Spacing.md) {
        ForEach(states, id: \.self) { state in
            UpdateStatusView(state: state, onCheck: {}, onInstall: {})
            Divider()
        }
    }
    .padding()
    .frame(width: Theme.settingsWidth)
    .background(Theme.background)
}
