/// The most columns and rows a grid may have in one area: the limits in
/// ``GridOptions`` fitted to the area's orientation.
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
/// A square area counts as landscape (see ``DisplayOrientation``), so the
/// limits apply as named there.
struct GridLimits: Hashable, Sendable {
    /// Most columns a grid may have in the area.
    let columns: Int
    /// Most rows a grid may have in the area.
    let rows: Int

    /// The limits in `options` for an area with `orientation`.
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
