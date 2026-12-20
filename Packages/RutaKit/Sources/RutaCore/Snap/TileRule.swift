import CoreGraphics

/// Whether a display is wider than it is tall.
///
/// Snapping uses it to lay thirds along a display's long side. The smart grid
/// uses it to fit its column and row limits to the display (``GridLimits``)
/// and to break ties between shapes. Both take it from the display, by
/// ``init(of:)``, so they always agree about which way a display faces.
public enum DisplayOrientation: Hashable, Sendable {
    /// Wider than tall, or square.
    case landscape
    /// Taller than wide.
    case portrait

    /// The orientation of `display`'s full frame. A square display counts as landscape.
    ///
    /// The full frame, not the visible frame or the usable area: orientation
    /// belongs to the display itself and shouldn't change because the Dock
    /// sits on one side. On a 1920×1920 display, a Dock down the left side
    /// leaves a visible frame taller than wide, and one along the bottom
    /// leaves it wider than tall; the display is landscape either way.
    public init(of display: Display) {
        self.init(displaySize: display.frame.size)
    }

    /// The orientation of a display whose full frame is `displaySize`, for a
    /// display Ruta draws rather than reads, such as the Settings preview's.
    ///
    /// A square counts as landscape: either answer would do for a square, and
    /// this one rule keeps snapping and the grid agreeing about it. Pass the
    /// whole display's size, never a usable area (see ``init(of:)``).
    public init(displaySize: CGSize) {
        self = displaySize.width >= displaySize.height ? .landscape : .portrait
    }

    /// The longer axis: x on a landscape display, y on a portrait one.
    var longAxis: LayoutAxis {
        switch self {
        case .landscape: .horizontal
        case .portrait: .vertical
        }
    }
}

/// The axis a tiling action chooses the window's size along.
enum TileAxis: Hashable, Sendable {
    /// Always this axis: x for the left and right halves, y for the top and bottom halves.
    case fixed(LayoutAxis)
    /// The display's long axis. Thirds use it, so a portrait display gets
    /// three rows (first = top) rather than three narrow columns.
    case long

    /// The concrete axis on a display with `orientation`.
    func resolved(for orientation: DisplayOrientation) -> LayoutAxis {
        switch self {
        case .fixed(let axis): axis
        case .long: orientation.longAxis
        }
    }
}

/// How a tiling action carves a window's frame out of the usable area.
///
/// A rule takes a fraction of one axis (the *main* axis) at an anchor, and a
/// fixed slice of the other axis (the *cross* axis). "Left half" is ½ of x at
/// the leading end, and all of y. "Bottom right" is ½ of x at the trailing end,
/// and the trailing ½ of y. Maximize is all of both.
///
/// Pressing the same hotkey again moves through ``sizes`` on the main axis,
/// which is how a left half becomes ⅔ and then ⅓ of the width.
struct TileRule: Hashable, Sendable {
    /// The main axis: the one whose size the action chooses and cycles.
    let axis: TileAxis
    /// Where the window sits along the main axis.
    let anchor: SnapAnchor
    /// The sizes along the main axis, in cycle order. The first is the
    /// action's own size. Never empty.
    let sizes: [SnapFraction]
    /// The window's slice of the cross axis. It doesn't cycle.
    let crossSlice: AxisSlice

    /// The sizes halves and quarters cycle through on repeated presses: ½ → ⅔ → ⅓.
    static let halfCycle: [SnapFraction] = [.half, .twoThirds, .third]

    /// A half of the area: ½ of `axis` at `anchor`, and all of the other axis.
    static func half(along axis: LayoutAxis, at anchor: SnapAnchor) -> TileRule {
        TileRule(axis: .fixed(axis), anchor: anchor, sizes: halfCycle, crossSlice: .whole)
    }

    /// A quarter of the area. Its width cycles like a left or right half; its
    /// height stays half of the area.
    static func quarter(horizontal: SnapAnchor, vertical: SnapAnchor) -> TileRule {
        TileRule(
            axis: .fixed(.horizontal),
            anchor: horizontal,
            sizes: halfCycle,
            crossSlice: AxisSlice(fraction: .half, anchor: vertical)
        )
    }

    /// A third or two-thirds of the display's long axis, and all of the other axis.
    static func alongLongAxis(_ fraction: SnapFraction, at anchor: SnapAnchor) -> TileRule {
        TileRule(axis: .long, anchor: anchor, sizes: [fraction], crossSlice: .whole)
    }

    /// The whole area. All of both axes, so which one is "main" doesn't matter.
    static let maximize = TileRule(axis: .fixed(.horizontal), anchor: .leading, sizes: [.whole], crossSlice: .whole)

    /// The frame for `size` along the main axis, inside `area`, with `gap`
    /// points between neighboring cells.
    ///
    /// Each axis is an ``AxisDivision``, so the frame is already on whole
    /// points and inside `area`, and it matches the smart grid's cells for
    /// the same area and gap.
    func frame(size: SnapFraction, in area: CGRect, gap: CGFloat, orientation: DisplayOrientation) -> CGRect {
        let mainAxis = axis.resolved(for: orientation)
        let main = area.segment(along: mainAxis).slice(AxisSlice(fraction: size, anchor: anchor), gap: gap)
        let cross = area.segment(along: mainAxis.other).slice(crossSlice, gap: gap)
        switch mainAxis {
        case .horizontal: return CGRect(horizontal: main, vertical: cross)
        case .vertical: return CGRect(horizontal: cross, vertical: main)
        }
    }
}
