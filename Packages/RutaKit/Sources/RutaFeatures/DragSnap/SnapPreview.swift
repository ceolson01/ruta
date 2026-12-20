import CoreGraphics
import RutaCore

/// Where a dragged window would go if it were dropped now: what the app
/// draws while the pointer is in a snap zone.
public struct SnapPreview: Hashable, Sendable {
    /// The exact frame the window would get, gaps included, in global
    /// display coordinates.
    public let frame: CGRect
    /// The display the frame is on.
    public let display: Display
    /// The zone the pointer is in.
    public let zone: SnapZone
    /// The window being dragged, so the preview can sit just below it.
    public let window: WindowID

    /// A preview of `window` going to `frame` on `display`, for `zone`.
    public init(frame: CGRect, display: Display, zone: SnapZone, window: WindowID) {
        self.frame = frame
        self.display = display
        self.zone = zone
        self.window = window
    }
}
