/// One of macOS's own drag-to-tile switches, in System Settings, Desktop &
/// Dock, under Windows.
///
/// They act on the same drags as Ruta's snap areas. With one on, a window
/// dropped at a screen edge is tiled by macOS and snapped by Ruta at once,
/// and whichever move lands last wins, so the window can end up in either
/// place. Ruta can't stop macOS doing it, and doesn't change the user's
/// System Settings for them: the app points them to the switch.
///
/// ("Hold ⌥ key while dragging windows to tile" isn't here: it only acts
/// while Option is held, so an ordinary drag never meets it.)
public enum SystemTilingSetting: CaseIterable, Hashable, Sendable {
    /// "Drag windows to left or right edge of screen to tile": halves at the
    /// side edges, quarters at the corners.
    case sideEdges
    /// "Drag windows to menu bar to fill screen".
    case menuBar

    /// The snap zones whose drops this switch tiles too.
    public var zones: Set<SnapZone> {
        switch self {
        case .sideEdges:
            [.leftEdge, .rightEdge, .topLeftCorner, .topRightCorner, .bottomLeftCorner, .bottomRightCorner]
        case .menuBar:
            [.topEdge]
        }
    }
}

extension SnapAreaOptions {
    /// The switches among `enabled` that tile drops these snap areas snap
    /// too, in the order System Settings lists them. None while snap areas
    /// are off.
    public func clashes(with enabled: Set<SystemTilingSetting>) -> [SystemTilingSetting] {
        guard isEnabled else { return [] }
        return SystemTilingSetting.allCases.filter { setting in
            enabled.contains(setting) && !setting.zones.isDisjoint(with: enabledZones)
        }
    }
}
