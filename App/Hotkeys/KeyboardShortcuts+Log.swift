import KeyboardShortcuts

// The hotkeys log (`Logger.ruta(.hotkeys)`) names shortcuts and their keys
// in the clear: `snap-left-half`, `tile-group-<UUID>`, `⌃⌥←` say nothing
// about the user. A group's own name is the user's words, so anything that
// logs one marks it `privacy: .private`.

extension KeyboardShortcuts.Name {
    /// The key combination stored under this name right now, written the
    /// way the Settings recorder shows it (`⌃⌥←`), or "no shortcut".
    var loggedKeys: String {
        KeyboardShortcuts.getShortcut(for: self)?.description ?? "no shortcut"
    }
}
