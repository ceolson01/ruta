import AppKit
import RutaCore

/// Decides where the app picker opens: centered on the display the user is
/// working on.
///
/// That's the display with the focused window, because the tile command the
/// picker ends with lays the windows out there too (see `TargetDisplayRule`).
/// Without a focused window it opens on the screen with the mouse pointer,
/// because it opens before it has read the windows that decide; once they
/// are read it moves to the display tiling will act on, so it never lists
/// one display's apps while sitting on another.
enum AppPickerPlacement {
    /// The screen showing most of `focusedWindowFrame`, or the screen with
    /// the mouse pointer when there's no focused window or it's off every
    /// screen. Nil only when no screen is connected.
    ///
    /// - Parameter focusedWindowFrame: In global display coordinates (origin
    ///   top-left), as ``WindowSnapshot/frame`` gives it.
    static func screen(forFocusedWindowFrame focusedWindowFrame: CGRect?) -> NSScreen? {
        let screens = NSScreen.screens
        // The first screen is the primary display, whose height anchors the
        // flip between global and AppKit coordinates.
        guard let primary = screens.first else { return nil }
        if let focusedWindowFrame {
            let frame = CoordinateConversion.appKitRect(
                fromGlobal: focusedWindowFrame, primaryDisplayHeight: primary.frame.height)
            let overlaps = screens.map { screen in (screen, screen.frame.intersection(frame).area) }
            if let best = overlaps.max(by: { $0.1 < $1.1 }), best.1 > 0 {
                return best.0
            }
        }
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? primary
    }

    /// The screen showing `display`, matched by frame. Nil when it's no
    /// longer connected.
    static func screen(showing display: Display) -> NSScreen? {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return nil }
        let frame = CoordinateConversion.appKitRect(
            fromGlobal: display.frame, primaryDisplayHeight: primary.frame.height)
        return screens.first { $0.frame == frame }
    }

    /// The origin that centers a window of `size` in `area`, both in AppKit
    /// coordinates. Rounded to whole points, so the content isn't drawn
    /// across pixel boundaries.
    static func origin(for size: CGSize, centeredIn area: CGRect) -> CGPoint {
        CGPoint(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded())
    }
}
