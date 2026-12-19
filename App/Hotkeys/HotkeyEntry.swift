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

/// The groups the Shortcuts settings tab lists hotkeys under, in this order.
enum HotkeySection: String, CaseIterable, Identifiable, Sendable {
    case halves
    case quarters
    case thirds
    case window
    case displays
    case tiling
    case groups

    /// `Identifiable` conformance: each case is its own identity.
    var id: Self { self }

    /// The section heading.
    var title: String {
        switch self {
        case .halves: "Halves"
        case .quarters: "Quarters"
        case .thirds: "Thirds"
        case .window: "Size and Position"
        case .displays: "Displays"
        case .tiling: "Tiling"
        case .groups: "Groups"
        }
    }
}

/// One rebindable hotkey: its KeyboardShortcuts name (which stores the key
/// combination in UserDefaults), how it's shown, and what it does.
struct HotkeyEntry: Hashable, Identifiable, Sendable {
    /// The stored shortcut's name. Stable across launches: it's the command's
    /// identifier (`snap-left-half`, `tile-group-<UUID>`), so renaming a
    /// title never loses the user's choice.
    let name: KeyboardShortcuts.Name
    /// The label in Settings.
    let title: String
    /// The SF Symbol shown beside the title.
    let symbolName: String
    /// Where Settings lists it.
    let section: HotkeySection
    /// What pressing it does.
    let action: HotkeyAction

    /// `Identifiable` conformance: the name is unique.
    var id: String { name.rawValue }
}
