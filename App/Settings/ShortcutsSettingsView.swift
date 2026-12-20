import SwiftUI

/// The Shortcuts tab: a recorder for every built-in hotkey, in the menu's
/// sections and order (``ActionSection``), with the menu's diagrams, so an
/// action is found in the same place in both.
///
/// Group hotkeys are recorded in the Groups tab, next to the group they
/// start.
struct ShortcutsSettingsView: View {
    @Environment(HotkeyCatalog.self) private var catalog
    /// Whether the "Restore Defaults" confirmation is showing.
    @State private var isConfirmingRestore = false

    var body: some View {
        Form {
            ForEach(ActionSection.allCases) { section in
                ActionSectionView(section: section) {
                    ForEach(section.actions.compactMap(catalog.entry(for:))) { entry in
                        ShortcutRow(entry: entry)
                    }
                }
            }

            // Never shown while some section lists every built-in hotkey's
            // action; there so that one added to the catalog but to no
            // section can still be recorded.
            let unsectioned = Self.unsectionedEntries
            if !unsectioned.isEmpty {
                Section {
                    ForEach(unsectioned) { entry in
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

    /// The built-in hotkeys that no ``ActionSection`` lists.
    private static let unsectionedEntries: [HotkeyEntry] = {
        let sectioned = Set(ActionSection.allCases.flatMap(\.actions))
        return HotkeyCatalog.standardEntries.filter { !sectioned.contains($0.action) }
    }()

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
