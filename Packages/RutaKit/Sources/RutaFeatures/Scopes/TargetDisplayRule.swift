import CoreGraphics
import RutaCore

/// Which display a tile command arranges windows on, and which windows are
/// on it.
///
/// ``ScopeResolver`` applies this rule to every tile command, and the app
/// picker applies it to the apps it offers
/// (``PickableApp/apps(owning:ignoring:on:)``), so the picker lists and
/// counts exactly the windows that tiling the picked apps moves. Keeping the
/// rule in one type means the two can't drift apart.
///
/// ## The rule
/// - **With a focused window**, its display, because that's where the user
///   is looking, even when the focused window itself isn't one of the
///   windows to tile.
/// - **Without one**, the display of the frontmost window to tile.
/// - **Which windows.** A window is on the display it overlaps the most
///   (``ScreenLayout/display(for:)``). Only windows on the target display are
///   tiled, so one key press never drags windows across displays.
public struct TargetDisplayRule: Sendable {
    /// The connected displays.
    public let layout: ScreenLayout
    /// The display with the focused window, or nil without a focused window
    /// (or without any display).
    private let focusedDisplay: Display?

    /// The rule for one moment: these displays, and the focused window then.
    ///
    /// - Parameters:
    ///   - layout: The connected displays.
    ///   - focusedWindowFrame: The focused window's frame, in global display
    ///     coordinates, or nil when no window is focused.
    public init(layout: ScreenLayout, focusedWindowFrame: CGRect?) {
        self.layout = layout
        self.focusedDisplay = focusedWindowFrame.flatMap(layout.display(for:))
    }

    /// The display to tile `windows` on: the focused window's display, or
    /// without one, the display of the first of `windows`.
    ///
    /// - Parameter windows: The windows that could be tiled, front to back
    ///   in stacking order, so the first is the frontmost.
    /// - Returns: Nil when there's no focused window and `windows` is empty,
    ///   or when no display is connected.
    public func targetDisplay(for windows: [WindowSnapshot]) -> Display? {
        if let focusedDisplay {
            return focusedDisplay
        }
        return windows.first.flatMap { layout.display(for: $0.frame) }
    }

    /// The windows in `windows` that are on `display`, in the same order.
    public func windows(_ windows: [WindowSnapshot], on display: Display) -> [WindowSnapshot] {
        windows.filter { layout.display(for: $0.frame)?.id == display.id }
    }
}
