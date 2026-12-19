import AppKit
import CoreGraphics
import RutaCore

/// What AppKit says about one screen, still in AppKit coordinates.
///
/// A plain value copied out of `NSScreen`, so the conversion to RutaCore's
/// ``Display`` is a pure function that tests can check with made-up screens.
struct ScreenDescription: Hashable, Sendable {
    /// Nil only if AppKit omits the screen number, which it doesn't do for
    /// real screens. A screen without one can't be identified, so it's left
    /// out of the layout.
    let displayID: DisplayID?
    let name: String
    /// The whole screen, in AppKit coordinates (origin bottom-left, y up).
    let frame: CGRect
    /// The screen minus the menu bar and the Dock, in AppKit coordinates.
    let visibleFrame: CGRect
}

extension ScreenDescription {
    /// The key for the screen's `CGDirectDisplayID` in `NSScreen.deviceDescription`.
    private static let screenNumberKey = NSDeviceDescriptionKey("NSScreenNumber")

    /// Copies what Ruta needs out of `screen`. On the main actor because
    /// `NSScreen` may only be used there.
    @MainActor
    init(_ screen: NSScreen) {
        let number = screen.deviceDescription[Self.screenNumberKey] as? NSNumber
        self.init(
            displayID: number.map { DisplayID(rawValue: $0.uint32Value) },
            name: screen.localizedName,
            frame: screen.frame,
            visibleFrame: screen.visibleFrame
        )
    }
}

extension ScreenLayout {
    /// Builds the layout from AppKit's screens, converting every frame to
    /// global display coordinates.
    ///
    /// - Parameter screens: In `NSScreen.screens` order. The first screen is
    ///   the primary display: it holds the menu bar, and its height anchors
    ///   the flip from AppKit's bottom-left origin to the top-left one Ruta
    ///   uses. That holds even if the primary screen itself is left out for
    ///   lack of an ID.
    init(appKitScreens screens: [ScreenDescription]) {
        guard let primary = screens.first else {
            self.init(displays: [])
            return
        }
        let primaryHeight = primary.frame.height
        let displays = screens.enumerated().compactMap { index, screen -> Display? in
            guard let id = screen.displayID else { return nil }
            return Display(
                id: id,
                name: screen.name,
                frame: CoordinateConversion.globalRect(fromAppKit: screen.frame, primaryDisplayHeight: primaryHeight),
                visibleFrame: CoordinateConversion.globalRect(
                    fromAppKit: screen.visibleFrame, primaryDisplayHeight: primaryHeight),
                isPrimary: index == 0
            )
        }
        self.init(displays: displays)
    }
}
