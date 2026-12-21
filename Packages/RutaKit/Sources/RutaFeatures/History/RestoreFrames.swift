import CoreGraphics
import RutaCore

/// Where each window was before Ruta started moving it, for "Restore"; and
/// whether the size Ruta left it at is one Ruta chose, for giving a window
/// dragged away its own size back.
///
/// ## Streaks
/// Pressing Ctrl+Opt+Left, then Ctrl+Opt+Up, then Restore should put the
/// window back where *you* had it, not where the first snap put it. So
/// moves are grouped into a *streak*: consecutive moves by Ruta with no move
/// by anyone else in between. The restore frame is where the window was
/// before the streak's first move.
///
/// A streak continues while each new move starts where the previous one left
/// the window (within ``FrameMatch/tolerance``). If the window is found
/// anywhere else, someone else moved it: the old streak is over, and the
/// next move by Ruta starts a new one from there. Restoring ends the streak.
///
/// ## Whose size
/// Each streak also keeps a mark: whether the size its latest move left the
/// window at is one Ruta chose by placing it (see ``MoveSizing``). A snap
/// that fills a set part of the screen, a drop on a snap zone and a grid
/// tile set it; Make Larger and Make Smaller clear it; centering and moving
/// to another display leave it as it was. Undo clears it too: it can't tell
/// whether the size it puts back was Ruta's or the user's, so it plays safe
/// (``MoveSizing/unknown``), at the cost of keeping a size Ruta chose after
/// undoing one snap into another. A streak starts out cleared, because the
/// size the window had before it was the user's own. Only a window at a
/// size Ruta chose gets its own size back when it's dragged away
/// (``sizeToRestore(for:at:)``).
///
/// ## When it's asked
/// Nothing here listens for window events. Every question comes with the
/// window's frame from a fresh reading:
/// - A command (Restore, say) asks with the frame Accessibility reports as
///   it runs.
/// - Drag-to-snap asks, through the dispatcher, as a drag begins, with the
///   window server's frame at the press: by then the drag has moved the
///   window, so its frame now is never where Ruta left it. The dispatcher
///   asks again, with that same frame, as it gives the size back.
///
/// Ruta's own resize, giving a window dragged away its size back, is
/// deliberately not recorded. It's part of the user's drag, and leaving the
/// streak as it was means a drop on a snap zone that follows still
/// continues it: the drop's move starts from the frame at the press
/// (``WindowSnapRequest/frameBeforeDrag``), where the streak left the
/// window, so Restore still returns it to the user's own frame. Let go
/// anywhere else, the window is no longer where the streak left it, and the
/// streak is over, as after any move by hand.
struct RestoreFrames {
    /// How many windows are remembered. Windows that close are never
    /// reported here, so without a limit the table would grow for as long as
    /// Ruta runs; the windows moved longest ago are forgotten first. A
    /// hundred is far more windows than anyone snaps and then restores.
    static let capacity = 100

    /// One window's current streak.
    private struct Streak {
        /// Where the window was before the streak's first move.
        var restoreFrame: CGRect
        /// Where the streak's latest move left it.
        var lastFrame: CGRect
        /// Whether the size at ``lastFrame`` is one Ruta chose by placing
        /// the window: see "Whose size" above.
        var isSizeRutas: Bool
        /// When the latest move happened, counted in moves, to find the
        /// window moved longest ago.
        var lastMove: UInt64
    }

    private var streaks: [WindowID: Streak] = [:]
    private var moveCount: UInt64 = 0

    /// Extends or starts each moved window's streak.
    ///
    /// - Parameters:
    ///   - moves: The windows one plan moved.
    ///   - sizing: Who chose the size the moves left the windows at: the
    ///     same for every window one command moves.
    mutating func record(_ moves: [WindowMove], sizing: MoveSizing) {
        for move in moves {
            moveCount += 1
            if var streak = streaks[move.window], FrameMatch.matches(move.before, streak.lastFrame) {
                streak.lastFrame = move.after
                streak.isSizeRutas = sizing.leavesRutasSize(after: streak.isSizeRutas)
                streak.lastMove = moveCount
                streaks[move.window] = streak
            } else {
                streaks[move.window] = Streak(
                    restoreFrame: move.before, lastFrame: move.after,
                    isSizeRutas: sizing.leavesRutasSize(after: false), lastMove: moveCount)
            }
        }
        forgetOldestBeyondCapacity()
    }

    /// The frame to restore `window` to, given that it's at `frame` now; nil
    /// when its streak has ended because something else moved it, or Ruta
    /// never moved it.
    func restoreFrame(for window: WindowID, at frame: CGRect) -> CGRect? {
        currentStreak(for: window, at: frame)?.restoreFrame
    }

    /// The size to give `window` back if the user drags it away, given that
    /// it's at `frame` now: the size of its restore frame. Nil when:
    /// - It has no restore frame (``restoreFrame(for:at:)``): Ruta never
    ///   moved it, or someone else has since.
    /// - Its size isn't one Ruta chose (see "Whose size" above): the user
    ///   made it larger or smaller since, or Ruta only ever centered it, say.
    /// - The restore frame is the size it has now
    ///   (``FrameMatch/matches(_:_:)-(CGSize,CGSize)``), so giving it back
    ///   would change nothing.
    func sizeToRestore(for window: WindowID, at frame: CGRect) -> CGSize? {
        guard let streak = currentStreak(for: window, at: frame), streak.isSizeRutas,
            !FrameMatch.matches(streak.restoreFrame.size, frame.size)
        else { return nil }
        return streak.restoreFrame.size
    }

    /// Ends `window`'s streak, after restoring it.
    mutating func endStreak(for window: WindowID) {
        streaks[window] = nil
    }

    /// `window`'s streak, if it's at `frame`, where the streak left it.
    private func currentStreak(for window: WindowID, at frame: CGRect) -> Streak? {
        guard let streak = streaks[window], FrameMatch.matches(frame, streak.lastFrame) else { return nil }
        return streak
    }

    private mutating func forgetOldestBeyondCapacity() {
        while streaks.count > Self.capacity,
            let oldest = streaks.min(by: { $0.value.lastMove < $1.value.lastMove })?.key
        {
            streaks[oldest] = nil
        }
    }
}
