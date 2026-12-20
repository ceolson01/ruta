import KeyboardShortcuts
import RutaCore
import SwiftUI
import os

private let logger = Logger.ruta(.hotkeys)

/// A recorder for one of Ruta's hotkeys that refuses a key combination
/// another of them already uses.
///
/// KeyboardShortcuts' recorder already refuses combinations the system or
/// the main menu use, but not the app's own: two names on one combination
/// would both run on every press. So this asks the hotkey catalog
/// (``HotkeyCatalog/entry(using:except:)``) before storing anything, and a
/// clash is refused with an alert that names the hotkey using it, and
/// logged (notice, category `hotkeys`). Every recorder in Settings is one of
/// these: the Shortcuts tab's rows and the Groups editor's.
struct HotkeyRecorder: View {
    @Environment(HotkeyCatalog.self) private var catalog

    /// The hotkey to record.
    let entry: HotkeyEntry

    var body: some View {
        let catalog = catalog
        let name = entry.name
        KeyboardShortcuts.Recorder(for: name)
            .shortcutValidation { shortcut in
                guard let owner = catalog.entry(using: shortcut, except: name) else { return .allow }
                logger.notice(
                    """
                    Refused \(shortcut.description, privacy: .public) for \(name.rawValue, privacy: .public): \
                    \(owner.name.rawValue, privacy: .public) already uses it
                    """)
                let reason = "Already used by \u{201C}\(owner.title)\u{201D}."
                return .disallow(reason: reason)
            }
    }
}

#Preview("Hotkey recorder") {
    Form {
        if let entry = HotkeyCatalog.standardEntries.first {
            LabeledContent(entry.title) {
                HotkeyRecorder(entry: entry)
            }
        }
    }
    .formStyle(.grouped)
    .frame(width: Theme.settingsWidth)
    .previewEnvironment()
}
