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
                    Text(title)
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.text)
                    Text(message)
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
        switch stage {
        case .clashing(let settings), .stillOn(let settings), .partlyOff(let settings): settings
        case .allOff: []
        }
    }

    private var isAllSet: Bool {
        stage == .allOff
    }

    private var title: String {
        switch stage {
        case .clashing: "macOS also tiles dragged windows"
        case .stillOn(let settings): settings.count == 1 ? "It's still on" : "They're still on"
        case .partlyOff(let settings): settings.count == 1 ? "One more to go" : "Almost there"
        case .allOff: "All set"
        }
    }

    private var message: String {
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
