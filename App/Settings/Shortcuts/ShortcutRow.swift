import SwiftUI

/// One row of the Shortcuts tab: the action's diagram and title, as in the
/// menu, and a recorder for its key combination that refuses one already in
/// use.
struct ShortcutRow: View {
    /// The hotkey to record.
    let entry: HotkeyEntry

    var body: some View {
        LabeledContent {
            HotkeyRecorder(entry: entry)
        } label: {
            Label {
                Text(entry.title)
            } icon: {
                Image(entry.action.icon)
            }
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
    .previewEnvironment()
}
