import KeyboardShortcuts
import RutaCore

/// What pressing a hotkey does.
enum HotkeyAction: Hashable, Sendable {
    /// Carry out a command through the dispatcher.
    case command(RutaCommand)
    /// Open the "pick apps to tile" panel, or close it when it's open. UI
    /// only, so not a `RutaCommand`.
    case toggleAppPicker
}

/// One rebindable hotkey: its KeyboardShortcuts name (which stores the key
/// combination in UserDefaults), what it's called, and what it does.
///
/// Where a hotkey is shown, and with which diagram, isn't up to the entry:
/// the menu and the Shortcuts tab list actions in ``ActionSection``'s order
/// and look each one's entry up by ``action``.
struct HotkeyEntry: Hashable, Identifiable, Sendable {
    /// The stored shortcut's name. Stable across launches: it's the command's
    /// identifier (`snap-left-half`, `tile-group-<UUID>`), so renaming a
    /// title never loses the user's choice.
    let name: KeyboardShortcuts.Name
    /// What the hotkey is called: its action's title, or a group's name for
    /// a group's hotkey. Its row in Settings shows it, and a recorder that
    /// refuses a clash names the hotkey by it.
    let title: String
    /// What pressing it does.
    let action: HotkeyAction

    /// `Identifiable` conformance: the name is unique.
    var id: String { name.rawValue }
}
