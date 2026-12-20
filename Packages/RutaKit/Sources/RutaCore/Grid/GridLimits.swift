/// The most columns and rows a grid may have on one display: the limits in
/// ``GridOptions`` fitted to the display's orientation.
///
/// ``GridOptions/maxColumns`` and ``GridOptions/maxRows`` are named for a
/// landscape display, where there's more room across than down, so more
/// columns than rows. A portrait display has its room the other way round,
/// so there the limits swap: `maxColumns` caps the rows and `maxRows` the
/// columns. The grid follows the screen's long side, the way thirds do
/// (``TileAxis/long``).
///
/// Without the swap, a tall display would get the grid meant for a wide one:
/// 10 windows on a 1440×2560 portrait display would be forced into 3 rows of
/// 4 columns, slivers about 360 points wide and 850 tall. With it they get 4
/// rows of 3, about 480×640.
///
/// The orientation is the display's, from its full frame, not the shape of
/// the area being tiled: the Dock shouldn't decide it. A 1920×1920 display
/// with the Dock down its left side has a visible frame taller than wide,
/// yet it is square, so landscape (see ``DisplayOrientation``), and the
/// limits apply as named there, as they do with the Dock at the bottom.
/// Snapping decides its thirds by the same rule, so the two never disagree.
struct GridLimits: Hashable, Sendable {
    /// Most columns a grid may have on the display.
    let columns: Int
    /// Most rows a grid may have on the display.
    let rows: Int

    /// The limits in `options` on a display with `orientation`.
    init(_ options: GridOptions, for orientation: DisplayOrientation) {
        switch orientation {
        case .landscape:
            columns = options.maxColumns
            rows = options.maxRows
        case .portrait:
            columns = options.maxRows
            rows = options.maxColumns
        }
    }
}
