import Foundation

/// Something the user asked Ruta to do with windows.
///
/// Hotkeys, menu items and `ruta://` URLs all produce a `RutaCommand`. A
/// `CommandDispatcher` in RutaFeatures carries it out. Commands that only show
/// UI, such as opening the app picker or Settings, belong to the app target
/// and are not part of this type.
public enum RutaCommand: Hashable, Sendable {
    /// Snap the focused window.
    case snap(SnapAction)
    /// Put the focused window back where it was before Ruta last moved it.
    case restore
    /// Tile a set of windows into a smart grid.
    case tile(TileScope)
    /// Mark the focused window, or unmark it if it's already marked.
    case toggleMark
    /// Unmark every window.
    case clearMarks
    /// Put every window the last layout moved back where it was.
    case undoLayout
}

/// Which windows a tile command arranges. Every scope only includes eligible
/// windows on the display the focused window is on.
public enum TileScope: Hashable, Sendable {
    /// Every window of the frontmost app.
    case frontmostApp
    /// Every window of every app.
    case allVisible
    /// The windows of the apps in a saved group, in the group's app order.
    case group(AppGroup.ID)
    /// The windows of apps chosen on the fly, in the order given.
    case apps(bundleIDs: [String])
    /// The windows the user marked.
    case marked
}
