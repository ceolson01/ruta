import AppKit
import RutaCore

/// Finds the `NSScreen` for a rectangle in global display coordinates, the
/// coordinates window frames come in from Accessibility and the window list.
enum ScreenLookup {
    /// The screen showing most of `frame`, or the screen with the mouse
    /// pointer when `frame` is nil or off every screen. Nil only when no
    /// screen is connected.
    ///
    /// - Parameter frame: In global display coordinates (origin top-left).
    static func screen(showingMostOf frame: CGRect?) -> NSScreen? {
        let screens = NSScreen.screens
        // The first screen is the primary display, whose height anchors the
        // flip between global and AppKit coordinates.
        guard let primary = screens.first else { return nil }
        if let frame {
            let appKitFrame = CoordinateConversion.appKitRect(
                fromGlobal: frame, primaryDisplayHeight: primary.frame.height)
            let overlaps = screens.map { screen in (screen, screen.frame.intersection(appKitFrame).area) }
            if let best = overlaps.max(by: { $0.1 < $1.1 }), best.1 > 0 {
                return best.0
            }
        }
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? primary
    }
}
