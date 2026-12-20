import RutaCore
import RutaFeatures
import SwiftUI

/// Tells the user that macOS's own tiling acts on the same drags as Snap
/// Areas, names the switches to turn off exactly as System Settings does,
/// and says how it went once they're back (see ``SystemTilingCheck``).
struct SystemTilingNotice: View {
    let stage: SystemTilingCheck.Stage
    /// Opens Desktop & Dock in System Settings.
    let openDesktopAndDock: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
            Image(systemName: isAllSet ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(isAllSet ? Theme.secondaryAccent : Theme.caution)
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(Self.title(for: stage))
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.text)
                    Text(Self.message(for: stage))
                        .foregroundStyle(.secondary)
                }
                if !switches.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        ForEach(switches, id: \.self) { setting in
                            Text("“\(setting.systemSettingsLabel)”")
                                .foregroundStyle(Theme.text)
                        }
                    }
                    Button("Open Desktop & Dock", action: openDesktopAndDock)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
        .padding(.vertical, Theme.Spacing.xxs)
    }

    /// The switches still to turn off.
    private var switches: [SystemTilingSetting] {
        Self.switches(for: stage)
    }

    private var isAllSet: Bool {
        stage == .allOff
    }

    /// The switches still to turn off at `stage`.
    private static func switches(for stage: SystemTilingCheck.Stage) -> [SystemTilingSetting] {
        switch stage {
        case .clashing(let settings), .stillOn(let settings), .partlyOff(let settings): settings
        case .allOff: []
        }
    }

    private static func title(for stage: SystemTilingCheck.Stage) -> String {
        switch stage {
        case .clashing: "macOS also tiles dragged windows"
        case .stillOn(let settings): settings.count == 1 ? "It's still on" : "They're still on"
        case .partlyOff(let settings): settings.count == 1 ? "One more to go" : "Almost there"
        case .allOff: "All set"
        }
    }

    private static func message(for stage: SystemTilingCheck.Stage) -> String {
        switch stage {
        case .clashing(let settings), .stillOn(let settings):
            settings.count == 1
                ? "Turn this off in Desktop & Dock, under Windows, so only Ruta snaps:"
                : "Turn these off in Desktop & Dock, under Windows, so only Ruta snaps:"
        case .partlyOff(let settings):
            settings.count == 1 ? "Turn this off too:" : "Turn these off too:"
        case .allOff:
            "Only Ruta snaps dragged windows now."
        }
    }

    /// Everything the notice says at `stage`, as one sentence for VoiceOver:
    /// the title, the message and the switches, by their names in System
    /// Settings.
    static func announcement(for stage: SystemTilingCheck.Stage) -> String {
        let labels = switches(for: stage).map { "“\($0.systemSettingsLabel)”" }.joined(separator: ", ")
        return [title(for: stage) + ".", message(for: stage), labels].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

extension View {
    /// Has VoiceOver read out the Snap Areas notice when it changes.
    ///
    /// The notice changes away from VoiceOver's focus: under the switch or
    /// zone the user has just turned on, or as the user comes back from
    /// System Settings, when focus lands on the window rather than the
    /// notice. Without this they wouldn't hear whether turning macOS's
    /// switches off worked.
    ///
    /// Only changes after the first read of macOS's switches are announced:
    /// the notice that read brings is part of the tab appearing, which
    /// VoiceOver reads anyway. A notice going away isn't announced either:
    /// that's usually the user turning Snap Areas or a zone off, which the
    /// switch or the diagram already says.
    ///
    /// - Parameters:
    ///   - stage: What the notice says now; nil for no notice.
    ///   - hasRead: Whether macOS's switches have been read yet
    ///     (``SystemTilingCheck/hasRead``).
    func announcesSystemTilingNotice(_ stage: SystemTilingCheck.Stage?, hasRead: Bool) -> some View {
        onChange(of: SystemTilingNoticeState(stage: stage, hasRead: hasRead)) { old, new in
            guard old.hasRead, let stage = new.stage else { return }
            AccessibilityNotification.Announcement(SystemTilingNotice.announcement(for: stage)).post()
        }
    }
}

/// The notice's stage, and whether macOS's switches had been read by then,
/// so a change can be told apart from the first read.
private struct SystemTilingNoticeState: Equatable {
    let stage: SystemTilingCheck.Stage?
    let hasRead: Bool
}

#Preview("Clashing") {
    Form {
        Section {
            SystemTilingNotice(stage: .clashing([.sideEdges, .menuBar]), openDesktopAndDock: {})
        }
    }
    .formStyle(.grouped)
    .frame(width: Theme.settingsWidth)
}

#Preview("One more to go") {
    Form {
        Section {
            SystemTilingNotice(stage: .partlyOff([.menuBar]), openDesktopAndDock: {})
        }
    }
    .formStyle(.grouped)
    .frame(width: Theme.settingsWidth)
}

#Preview("All set") {
    Form {
        Section {
            SystemTilingNotice(stage: .allOff, openDesktopAndDock: {})
        }
    }
    .formStyle(.grouped)
    .frame(width: Theme.settingsWidth)
}
