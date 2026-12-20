import RutaCore

/// Something the user can do from the menu, a hotkey or Settings: a
/// command, or opening the app picker.
///
/// The menu's items (``ActionMenuItem``), the hotkeys (``HotkeyEntry``) and
/// the Shortcuts tab's rows all name what they do with one of these, so one
/// action is one value wherever it's offered. ``ActionSection`` lists them in
/// the order the menu and Settings show them, and `Presentation.swift` gives
/// each its title and diagram.
///
/// It isn't a `RutaCommand` because the app picker is UI: it asks which
/// apps to tile, and only then does a command (`.tile(.apps(bundleIDs:))`)
/// run.
enum UserAction: Hashable, Sendable {
    /// Carry out a command through the dispatcher.
    case command(RutaCommand)
    /// Open the "pick apps to tile" panel. Its hotkey also closes the panel
    /// when it's open; the menu can only open it, since the panel and the
    /// menu are never open together.
    case toggleAppPicker
}
