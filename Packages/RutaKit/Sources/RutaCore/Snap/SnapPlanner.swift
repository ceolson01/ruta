import CoreGraphics

/// Computes where a single window goes for a ``SnapAction``. Pure: no side effects.
///
/// Every frame lies inside the *usable area* of a display: its visible frame
/// (without the menu bar and Dock) minus the screen-edge gaps, as
/// ``Display/usableFrame(gaps:)`` defines it. Tiling actions (halves,
/// quarters, thirds, maximize) split that area into equal cells with
/// ``GapOptions/inner`` points between neighbors, exactly as the smart grid
/// does. So two windows snapped side by side meet with exactly one gap between
/// them, and a ⅔ window next to a ⅓ window fills the area.
///
/// Frames come back on whole points. The planner first shrinks the usable
/// area to whole points (a screen-edge gap of 7.5 leaves it on half points),
/// then rounds each result edge by edge. Rounding to the nearest whole point
/// never crosses one, so a frame inside the whole-point area is still inside
/// it after rounding, and the gaps stay exact too.
///
/// The planner itself is a dispatcher: ``SnapAction/behavior`` says what each
/// action means, and ``TileRule``, ``WindowResize`` and ``SnapGeometry`` do
/// the arithmetic.
public struct SnapPlanner: Sendable {
    /// The space between neighboring tiles, and between tiles and the screen
    /// edges. Always validated: see ``init(gaps:options:)``.
    public let gaps: GapOptions
    /// Whether repeated presses cycle sizes, and how far "larger" and
    /// "smaller" go. Always validated: see ``init(gaps:options:)``.
    public let options: SnapOptions

    /// A planner for these settings.
    ///
    /// Both are validated here (``GapOptions/validated()`` and
    /// ``SnapOptions/validated()``), so the planner works with any values,
    /// including ones from a hand-edited config that never went through
    /// ``RutaConfig/validated()``. The rules live in those two methods only.
    public init(gaps: GapOptions, options: SnapOptions) {
        self.gaps = gaps.validated()
        self.options = options.validated()
    }

    /// How many sizes pressing `action` repeatedly cycles through.
    /// 1 means the action doesn't cycle.
    ///
    /// With ``SnapOptions/cycleOnRepeat`` on, the four halves and the four
    /// quarters cycle ½ → ⅔ → ⅓ along the axis they split, so they have 3.
    /// Every other action has 1, and with cycling off every action has 1.
    public func variantCount(for action: SnapAction) -> Int {
        guard options.cycleOnRepeat, case .tile(let rule) = action.behavior else { return 1 }
        return rule.sizes.count
    }

    /// The target frame for `action`.
    ///
    /// - Parameters:
    ///   - variant: Which size in the cycle, starting at 0. Wraps around in
    ///     both directions, so -1 is the last size.
    ///   - window: The window's current frame.
    ///   - layout: The connected displays. The window's display is the one
    ///     its frame overlaps most.
    /// - Returns: A frame on whole points, in global display coordinates. Nil
    ///   when the action doesn't apply: ``SnapAction/nextDisplay`` or
    ///   ``SnapAction/previousDisplay`` with one display, no displays at all,
    ///   or screen-edge gaps so large that a display has no usable area left.
    public func frame(for action: SnapAction, variant: Int, window: CGRect, layout: ScreenLayout) -> CGRect? {
        guard let display = layout.display(for: window), let area = usableArea(of: display) else {
            return nil
        }
        let target: CGRect?
        switch action.behavior {
        case .tile(let rule):
            let size = rule.sizes[variant.wrapped(into: variantCount(for: action))]
            target = rule.frame(size: size, in: area, gap: gaps.inner, orientation: DisplayOrientation(of: display))
        case .center:
            target = SnapGeometry.center(window, in: area)
        case .resize(let direction):
            target = WindowResize(direction: direction, step: options.resizeStep).frame(resizing: window, in: area)
        case .moveToDisplay(let direction):
            target = frame(moving: window, from: display, area: area, toward: direction, in: layout)
        }
        return target.map(SnapGeometry.roundedToWholePoints)
    }

    /// `window` carried from `area` on `display` to the usable area of the
    /// neighboring display in `direction`, keeping its relative position and size.
    private func frame(
        moving window: CGRect, from display: Display, area: CGRect, toward direction: DisplayDirection,
        in layout: ScreenLayout
    ) -> CGRect? {
        guard let destination = direction.neighbor(of: display, in: layout),
            let destinationArea = usableArea(of: destination)
        else {
            return nil
        }
        return SnapGeometry.transfer(window, from: area, to: destinationArea)
    }

    /// `display`'s usable area shrunk to whole points, or nil when the
    /// screen-edge gaps leave no room.
    ///
    /// Every action works inside this whole-point area, which is what keeps
    /// rounded frames inside the usable area (see the type's discussion). An
    /// empty area has nowhere to put a window, and mapping a window out of it
    /// would divide by zero, so the planner treats it as "doesn't apply".
    private func usableArea(of display: Display) -> CGRect? {
        let area = SnapGeometry.roundedInward(display.usableFrame(gaps: gaps))
        return area.isEmpty ? nil : area
    }
}
