import AppKit
import RutaCore

/// Reads the display arrangement from `NSScreen`: the AppKit adapter for
/// ``ScreenProviding``.
///
/// `NSScreen` is main-actor-only, so ``currentLayout()`` runs on the main
/// actor. It reads `NSScreen.screens` afresh on every call: displays come
/// and go, and AppKit already keeps that list current, so there's nothing to
/// cache. Frames are converted to global display coordinates here, at the
/// boundary, so nothing past this point sees AppKit's flipped y axis.
public struct AppKitScreenService: ScreenProviding {
    /// Creates the service. It holds no state: every call reads `NSScreen`.
    public init() {}

    /// Every connected display, in global display coordinates.
    @MainActor
    public func currentLayout() async -> ScreenLayout {
        ScreenLayout(appKitScreens: NSScreen.screens.map(ScreenDescription.init))
    }
}
