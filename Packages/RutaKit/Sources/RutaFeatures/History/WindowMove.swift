import CoreGraphics
import RutaCore

/// One window Ruta moved: where it was, and where it actually ended up.
struct WindowMove: Hashable, Sendable {
    /// The window that moved.
    let window: WindowID
    /// Its app's process, so undo can read just the apps it needs.
    let owner: ProcessID
    /// The window's frame before the move.
    let before: CGRect
    /// The frame the window actually took, which can differ from the plan's
    /// when the app adjusts the size.
    let after: CGRect

    /// Whether the move left the window where it was, within
    /// ``FrameMatch/tolerance``: maximizing a window that's already
    /// maximized, say. There's nothing to undo about such a move.
    var leftWindowInPlace: Bool {
        FrameMatch.matches(after, before)
    }

    /// The moves in `report` of `windows`, as they were before `report`'s
    /// plan was applied. Windows that failed to move aren't moves, so they're
    /// left out.
    static func moves(of windows: [WindowSnapshot], in report: ApplyReport) -> [WindowMove] {
        let actualFrames = report.actualFrames
        return windows.compactMap { window in
            actualFrames[window.id].map { after in
                WindowMove(window: window.id, owner: window.app.pid, before: window.frame, after: after)
            }
        }
    }
}
