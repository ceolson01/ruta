import CoreGraphics

extension SnapPlanner {
    /// The target frame for `action` on `display`, wherever the window is now.
    ///
    /// ``frame(for:variant:window:layout:)`` snaps a window on the display
    /// its frame overlaps most, which is right for a hotkey. A window dropped
    /// on a snap zone belongs on the display under the pointer instead: half
    /// of it may still hang over the display it came from. So this plans as
    /// if `display` were the only one connected, which makes it the window's
    /// display whatever the window's frame overlaps.
    ///
    /// Meant for the actions that fill part of a display (halves, quarters,
    /// thirds, maximize), which use the window's frame for nothing else. For
    /// the same reason it's nil for ``SnapAction/nextDisplay`` and
    /// ``SnapAction/previousDisplay``, which need another display to go to.
    ///
    /// - Parameters:
    ///   - variant: Which size in the cycle, as in ``frame(for:variant:window:layout:)``.
    ///   - window: The window's current frame.
    ///   - display: The display to snap the window on.
    public func frame(for action: SnapAction, variant: Int, window: CGRect, on display: Display) -> CGRect? {
        frame(for: action, variant: variant, window: window, layout: ScreenLayout(displays: [display]))
    }
}
