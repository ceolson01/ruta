import KeyboardShortcuts

extension KeyCaps {
    /// The keys of `shortcut`: one per modifier, in the order macOS menus
    /// show them (⌃⌥⇧⌘), then the key itself as KeyboardShortcuts names it.
    static func keys(of shortcut: KeyboardShortcuts.Shortcut) -> [String] {
        let modifiers = shortcut.modifiers.ks_symbolicRepresentation
        // The description is the modifier symbols followed by the key, so
        // what follows the modifiers is the key's name ("W", "↩", "F1").
        let key = String(shortcut.description.dropFirst(modifiers.count))
        return modifiers.map(String.init) + (key.isEmpty ? [] : [key])
    }
}
