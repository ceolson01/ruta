import SwiftUI

/// The Shortcuts tab: a recorder for every built-in hotkey, by section.
///
/// Group hotkeys are recorded in the Groups tab, next to the group they
/// start, so the ``HotkeySection/groups`` section is skipped here.
struct ShortcutsSettingsView: View {
    @Environment(HotkeyCatalog.self) private var catalog
    /// Whether the "Restore Defaults" confirmation is showing.
    @State private var isConfirmingRestore = false

    var body: some View {
        Form {
            ForEach(Self.sections) { section in
                Section(section.title) {
                    ForEach(catalog.entries(in: section)) { entry in
                        ShortcutRow(entry: entry)
                    }
                }
            }

            Section {
                Button("Restore Defaults…", role: .destructive) { isConfirmingRestore = true }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .confirmationDialog(
            "Restore all shortcuts to their defaults?", isPresented: $isConfirmingRestore
        ) {
            Button("Restore Defaults", role: .destructive, action: catalog.restoreDefaults)
        } message: {
            Text(restoreMessage)
        }
    }

    /// The sections listed here: all but groups.
    private static let sections = HotkeySection.allCases.filter { $0 != .groups }

    /// What restoring changes: every built-in shortcut, and any group
    /// shortcut that one of the defaults would clash with, named so the
    /// user knows which groups lose theirs. Worked out when the dialog
    /// shows, from the shortcuts stored then.
    private var restoreMessage: String {
        let replaced = "Shortcuts you recorded are replaced."
        let titles = catalog.entriesClearedByRestoringDefaults().map { "\u{201C}\($0.title)\u{201D}" }
        switch titles.count {
        case 0:
            return "\(replaced) Group shortcuts are not affected."
        case 1:
            return "\(replaced) The group \(titles.formatted(.list(type: .and))) uses one of the defaults,"
                + " so its shortcut is removed."
        default:
            return "\(replaced) The groups \(titles.formatted(.list(type: .and))) use defaults,"
                + " so their shortcuts are removed."
        }
    }
}

#Preview("Shortcuts") {
    ShortcutsSettingsView()
        .previewEnvironment()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
