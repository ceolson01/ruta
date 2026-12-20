import CoreGraphics

/// What a ``SnapAction`` does to a window, told without any particular window
/// or display: what a small picture of the action shows.
///
/// The menu bar menu and the Shortcuts settings draw every action as a
/// diagram of a screen. For the actions that put a window in a fixed place
/// (halves, quarters, thirds, maximize), the diagram fills that place, and the
/// place is measured from ``SnapPlanner`` itself (see
/// ``unitRegion(of:)``), never typed in by hand. So a diagram can't disagree
/// with what its action does, and a change to the planner reaches the menu by
/// itself. The other actions depend on the window, or on the other displays,
/// so they can only be named.
public enum SnapEffect: Hashable, Sendable {
    /// Puts the window in a fixed part of the screen, given in unit
    /// coordinates: fractions of the usable area, from (0, 0) at its top-left
    /// corner to (1, 1) at its bottom-right, with y growing downward like
    /// global display coordinates.
    case fills(CGRect)
    /// Keeps the window's size and centers it.
    case centers
    /// Makes the window bigger by one step.
    case grows
    /// Makes the window smaller by one step.
    case shrinks
    /// Carries the window to the next display.
    case movesToNextDisplay
    /// Carries the window to the previous display.
    case movesToPreviousDisplay
}

extension SnapAction {
    /// What this action does, for drawing it. See ``SnapEffect``.
    ///
    /// Read from ``behavior``, the one table of what each action means, so a
    /// new action gets the right effect without a second table to update.
    public var effect: SnapEffect {
        switch behavior {
        case .tile:
            // Every tiling action has a region on the reference screen (the
            // tests check each one), so the whole screen is never used.
            .fills(SnapEffect.unitRegion(of: self) ?? SnapEffect.wholeScreen)
        case .center: .centers
        case .resize(.larger): .grows
        case .resize(.smaller): .shrinks
        case .moveToDisplay(.next): .movesToNextDisplay
        case .moveToDisplay(.previous): .movesToPreviousDisplay
        }
    }
}

extension SnapEffect {
    /// The whole usable area, in unit coordinates.
    public static let wholeScreen = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// The part of the screen `action` puts a window in, in unit coordinates
    /// (see ``fills(_:)``), or nil for an action whose result depends on the
    /// window (center, larger, smaller) or on other displays (next and
    /// previous display).
    ///
    /// Asks ``SnapPlanner`` for the action's frame on a reference screen and
    /// divides by the screen's size. The reference is what a diagram can
    /// show:
    /// - No gaps. Gaps are a setting, and at the size of a menu icon they'd
    ///   be a fraction of a pixel.
    /// - The first size of the cycle, which is what one press does.
    /// - A landscape screen, where thirds are columns. On a portrait display
    ///   they're rows, and one picture can't show both.
    public static func unitRegion(of action: SnapAction) -> CGRect? {
        // Only tiling actions place a window without looking at it: center,
        // larger and smaller start from the window's own frame.
        guard case .tile = action.behavior,
            let frame = referencePlanner.frame(
                for: action, variant: 0, window: referenceWindow, layout: ScreenLayout(displays: [referenceDisplay]))
        else {
            return nil
        }
        let area = referenceDisplay.visibleFrame
        return CGRect(
            x: (frame.minX - area.minX) / area.width,
            y: (frame.minY - area.minY) / area.height,
            width: frame.width / area.width,
            height: frame.height / area.height)
    }

    /// The screen regions are measured on: 16:10, with no menu bar or Dock,
    /// so its usable area is the whole display. 2400 × 1500 splits into
    /// halves and thirds on whole points, so the planner's rounding never
    /// moves an edge and every region is an exact fraction.
    static let referenceDisplay = Display(
        id: DisplayID(rawValue: 0), name: "Reference",
        frame: CGRect(x: 0, y: 0, width: 2400, height: 1500),
        visibleFrame: CGRect(x: 0, y: 0, width: 2400, height: 1500),
        isPrimary: true)

    /// A planner without gaps. Cycling is on, as by default, which only
    /// matters for which size is first: ``unitRegion(of:)`` asks for variant 0.
    static let referencePlanner = SnapPlanner(gaps: .none, options: SnapOptions())

    /// Any window on the reference display. A tiling action ignores the
    /// window's frame; the planner only uses it to pick the display.
    static let referenceWindow = CGRect(x: 100, y: 100, width: 800, height: 600)
}
