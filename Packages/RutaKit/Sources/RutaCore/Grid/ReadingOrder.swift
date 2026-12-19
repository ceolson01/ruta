import CoreGraphics

/// Sorts windows the way a person reads a page: rows from top to bottom, and
/// each row from left to right.
///
/// Windows rarely line up to the point, so their tops are grouped into rows
/// with a tolerance. Grouping is anchored: a row starts at its topmost window,
/// and a window joins it when its top is within ``rowTolerance`` of that
/// anchor. Anchoring (rather than comparing each window with the previous
/// one) stops a staircase of slightly offset windows from chaining into one
/// endless row.
enum ReadingOrder {
    /// Windows whose tops are at most this many points below a row's topmost
    /// window belong to that row.
    ///
    /// 40 points absorbs the small offsets of hand-placed windows, of the
    /// cascade macOS applies to new windows, and of apps that round their size
    /// (a terminal resizes in whole lines, so it ends up a little off its
    /// target). It is far less than the height of any real row in a grid,
    /// which is hundreds of points, so separate rows never merge.
    static let rowTolerance: CGFloat = 40

    /// `windows` in reading order. Windows in the same row at the same x are
    /// ordered by ``WindowID``, so the result never depends on input order.
    static func sorted(_ windows: [WindowSnapshot]) -> [WindowSnapshot] {
        let topToBottom = windows.sorted { lhs, rhs in
            (lhs.frame.minY, lhs.frame.minX, lhs.id.rawValue) < (rhs.frame.minY, rhs.frame.minX, rhs.id.rawValue)
        }
        // Sorted top to bottom, each row's first window is its topmost one:
        // the anchor that later windows are measured against.
        var rows: [[WindowSnapshot]] = []
        for window in topToBottom {
            if let anchor = rows.last?.first, window.frame.minY - anchor.frame.minY <= rowTolerance {
                rows[rows.count - 1].append(window)
            } else {
                rows.append([window])
            }
        }
        return rows.flatMap { row in
            row.sorted { lhs, rhs in
                (lhs.frame.minX, lhs.id.rawValue) < (rhs.frame.minX, rhs.id.rawValue)
            }
        }
    }
}
