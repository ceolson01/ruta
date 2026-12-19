import CoreGraphics
import RutaCore

/// Where each window was before Ruta started moving it, for "Restore".
///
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
/// Nothing here listens for window events. The check happens when a command
/// runs, against the frame Accessibility reports right then.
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
        /// When the latest move happened, counted in moves, to find the
        /// window moved longest ago.
        var lastMove: UInt64
    }

    private var streaks: [WindowID: Streak] = [:]
    private var moveCount: UInt64 = 0

    /// Extends or starts each moved window's streak.
    mutating func record(_ moves: [WindowMove]) {
        for move in moves {
            moveCount += 1
            if var streak = streaks[move.window], FrameMatch.matches(move.before, streak.lastFrame) {
                streak.lastFrame = move.after
                streak.lastMove = moveCount
                streaks[move.window] = streak
            } else {
                streaks[move.window] = Streak(restoreFrame: move.before, lastFrame: move.after, lastMove: moveCount)
            }
        }
        forgetOldestBeyondCapacity()
    }

    /// The frame to restore `window` to, given that it's at `frame` now; nil
    /// when its streak has ended because something else moved it, or Ruta
    /// never moved it.
    func restoreFrame(for window: WindowID, at frame: CGRect) -> CGRect? {
        guard let streak = streaks[window], FrameMatch.matches(frame, streak.lastFrame) else { return nil }
        return streak.restoreFrame
    }

    /// Ends `window`'s streak, after restoring it.
    mutating func endStreak(for window: WindowID) {
        streaks[window] = nil
    }

    private mutating func forgetOldestBeyondCapacity() {
        while streaks.count > Self.capacity,
            let oldest = streaks.min(by: { $0.value.lastMove < $1.value.lastMove })?.key
        {
            streaks[oldest] = nil
        }
    }
}
