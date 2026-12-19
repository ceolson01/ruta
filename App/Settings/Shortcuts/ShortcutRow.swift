import KeyboardShortcuts
import SwiftUI

/// One row of the Shortcuts tab: the command's symbol and title, and a
/// recorder for its key combination.
struct ShortcutRow: View {
    /// The hotkey to record.
    let entry: HotkeyEntry

    var body: some View {
        LabeledContent {
            KeyboardShortcuts.Recorder(for: entry.name)
        } label: {
            Label(entry.title, systemImage: entry.symbolName)
        }
    }
}

#Preview("Shortcut row") {
    Form {
        if let entry = HotkeyCatalog.standardEntries.first {
            ShortcutRow(entry: entry)
        }
    }
    .formStyle(.grouped)
    .frame(width: Theme.settingsWidth)
}
