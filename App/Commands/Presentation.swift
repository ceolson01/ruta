import RutaCore

/// How a `SnapAction` appears in the menu and Settings.
extension SnapAction {
    /// The menu title.
    var title: String {
        switch self {
        case .leftHalf: "Left Half"
        case .rightHalf: "Right Half"
        case .topHalf: "Top Half"
        case .bottomHalf: "Bottom Half"
        case .topLeft: "Top Left"
        case .topRight: "Top Right"
        case .bottomLeft: "Bottom Left"
        case .bottomRight: "Bottom Right"
        case .firstThird: "First Third"
        case .centerThird: "Center Third"
        case .lastThird: "Last Third"
        case .firstTwoThirds: "First Two Thirds"
        case .lastTwoThirds: "Last Two Thirds"
        case .maximize: "Maximize"
        case .center: "Center"
        case .larger: "Larger"
        case .smaller: "Smaller"
        case .nextDisplay: "Next Display"
        case .previousDisplay: "Previous Display"
        }
    }

    /// The diagram beside the title in the menu and in Settings: the region
    /// the window goes to.
    var icon: ActionIcon { .snap(self) }

    /// An SF Symbol for the action, for the one place that shows symbols
    /// rather than diagrams: the zone tiles in the Snap Areas settings
    /// (`SnapZoneDiagram`).
    var symbolName: String {
        switch self {
        case .leftHalf: "rectangle.lefthalf.filled"
        case .rightHalf: "rectangle.righthalf.filled"
        case .topHalf: "rectangle.tophalf.filled"
        case .bottomHalf: "rectangle.bottomhalf.filled"
        case .topLeft: "rectangle.inset.topleft.filled"
        case .topRight: "rectangle.inset.topright.filled"
        case .bottomLeft: "rectangle.inset.bottomleft.filled"
        case .bottomRight: "rectangle.inset.bottomright.filled"
        case .firstThird: "rectangle.leadingthird.inset.filled"
        case .centerThird: "rectangle.center.inset.filled"
        case .lastThird: "rectangle.trailingthird.inset.filled"
        case .firstTwoThirds: "rectangle.leadingtwothirds.inset.filled"
        case .lastTwoThirds: "rectangle.trailingtwothirds.inset.filled"
        case .maximize: "arrow.up.left.and.arrow.down.right"
        case .center: "plus.rectangle"
        case .larger: "plus.magnifyingglass"
        case .smaller: "minus.magnifyingglass"
        case .nextDisplay: "arrow.right.to.line"
        case .previousDisplay: "arrow.left.to.line"
        }
    }
}

/// How a `RutaCommand` appears in the menu and the Shortcuts tab: a title
/// and an ``ActionIcon``, the diagram beside it.
extension RutaCommand {
    /// The menu title.
    var title: String {
        switch self {
        case .snap(let action): action.title
        case .restore: "Restore"
        case .tile(let scope): scope.title
        case .toggleMark: "Mark/Unmark Focused Window"
        case .clearMarks: "Clear Marks"
        case .undoLayout: "Undo Last Layout"
        }
    }

    /// The diagram beside the title in the menu and in Settings.
    var icon: ActionIcon {
        switch self {
        case .snap(let action): action.icon
        case .restore: .restore
        case .tile(let scope): scope.icon
        case .toggleMark: .markWindow
        case .clearMarks: .clearMarks
        case .undoLayout: .undoLayout
        }
    }
}

/// How a `TileScope` appears in the menu and the Shortcuts tab.
extension TileScope {
    /// The menu title.
    var title: String {
        switch self {
        case .frontmostApp: "Tile Frontmost App's Windows"
        case .allVisible: "Tile All Visible Windows"
        case .group: "Tile Group"
        case .apps: "Tile Picked Apps"
        case .marked: "Tile Marked Windows"
        }
    }

    /// The diagram beside the title in the menu and in Settings.
    var icon: ActionIcon {
        switch self {
        case .frontmostApp: .tileFrontmostApp
        case .allVisible: .tileAllVisible
        case .group: .tileGroup
        case .apps: .pickApps
        case .marked: .tileMarked
        }
    }
}

/// How a `HotkeyAction` appears in the menu and the Shortcuts tab, which
/// list the same actions (see ``ActionSection``).
extension HotkeyAction {
    /// The title: the command's, or the app picker's.
    var title: String {
        switch self {
        case .command(let command): command.title
        case .toggleAppPicker: "Pick Apps to Tile\u{2026}"
        }
    }

    /// The diagram beside the title.
    var icon: ActionIcon {
        switch self {
        case .command(let command): command.icon
        case .toggleAppPicker: .pickApps
        }
    }
}
