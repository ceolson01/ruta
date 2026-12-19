import CoreGraphics
import RutaCore

/// Decides which variant a snap or tile hotkey applies, so that pressing the
/// same hotkey again cycles: ½ → ⅔ → ⅓ for a snap, or through the
/// best-ranked grid shapes for a tile.
///
/// It remembers the last command, the variant it applied, and the frames it
/// left each window at (the frames the windows *actually* took, which an app
/// can adjust). At the next press of the same command it checks that exactly
/// the same windows are still exactly there, within ``FrameMatch/tolerance``.
/// If so, the press advances to the next variant, wrapping around; if not
/// (a window moved, opened or closed in between), the cycle starts again at
/// variant 0. Any other command resets it.
///
/// There's no time window and no event subscription: the check runs at the
/// key press, against frames read fresh from Accessibility, so the tracker
/// can't be fooled by a missed or late event.
struct CycleTracker {
    /// What the last cycling command did.
    private struct Press {
        let command: RutaCommand
        let variant: Int
        let variantCount: Int
        /// Where the press left each window.
        let frames: [WindowID: CGRect]
    }

    private var last: Press?

    /// Call when any command starts. A different command than the last ends
    /// the cycle, whether or not it moves windows itself.
    mutating func commandStarted(_ command: RutaCommand) {
        if last?.command != command {
            last = nil
        }
    }

    /// The variant `command` should apply to windows now at `frames`.
    ///
    /// The last variant plus one, wrapped, if the last press was the same
    /// command and left exactly these windows exactly here; otherwise 0.
    func variant(for command: RutaCommand, windowsAt frames: [WindowID: CGRect]) -> Int {
        guard let last, last.command == command, last.frames.count == frames.count,
            frames.allSatisfy({ id, frame in last.frames[id].map { FrameMatch.matches(frame, $0) } ?? false })
        else {
            return 0
        }
        return (last.variant + 1) % last.variantCount
    }

    /// Remembers that `command` applied `variant` of `variantCount` and left
    /// the windows at `frames`.
    ///
    /// - Parameters:
    ///   - variant: The variant asked for. It's wrapped into `variantCount`
    ///     here, because a planner wraps it the same way when the count
    ///     changed since the last press (cycling turned off, say).
    ///   - frames: Each window's actual frame after the move. A window that
    ///     failed to move stays where it was, so pass its old frame: an app
    ///     that refuses one window shouldn't stop the others from cycling.
    /// - Precondition: `variantCount` is at least 1 and `variant` isn't negative.
    mutating func record(
        _ command: RutaCommand, variant: Int, of variantCount: Int, leavingWindowsAt frames: [WindowID: CGRect]
    ) {
        precondition(variantCount > 0 && variant >= 0, "A variant is counted from 0 among at least one")
        last = Press(command: command, variant: variant % variantCount, variantCount: variantCount, frames: frames)
    }
}
