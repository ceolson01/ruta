import KeyboardShortcuts
import SwiftUI

/// The Shortcuts tab: a recorder for every built-in hotkey, by section.
///
/// Group hotkeys are recorded in the Groups tab, next to the group they
/// start, so the ``HotkeySection/groups`` section is skipped here.
struct ShortcutsSettingsView: View {
    @Environment(\.hotkeyCatalog) private var catalog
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
            Button("Restore Defaults", role: .destructive, action: restoreDefaults)
        } message: {
            Text("Shortcuts you recorded are replaced. Group shortcuts are not affected.")
        }
    }

    /// The sections listed here: all but groups.
    private static let sections = HotkeySection.allCases.filter { $0 != .groups }

    /// Puts every built-in hotkey back to its default. `reset` (not
    /// `resetAll`, which clears to nothing) applies each name's initial
    /// shortcut, and group names are left alone on purpose.
    private func restoreDefaults() {
        KeyboardShortcuts.reset(HotkeyCatalog.standardEntries.map(\.name))
    }
}

#Preview("Shortcuts") {
    ShortcutsSettingsView()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
