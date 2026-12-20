import AppKit
import RutaCore

/// Ruta's ``WindowHitTesting``: asks the window server which window a press
/// of the mouse button lands on.
///
/// Two quick requests to the window server, and never a message to the app,
/// so a busy app can't hold up a click:
/// 1. `NSWindow.windowNumber(at:belowWindowWithWindowNumber:)` names the
///    frontmost window a mouse-down at the point would hit, in any app. It's
///    the window server's own hit test: it passes over windows that let
///    clicks through (Ruta's snap preview among them) and windows whose
///    shape doesn't cover the point, which comparing frames couldn't tell.
/// 2. `CGWindowListCopyWindowInfo` for that one window gives its owner, its
///    layer and its frame.
///
/// That's all it reads: never the window's name, and nothing inside the
/// window. None of it needs Screen Recording permission.
///
/// A window on any layer but the one app windows live on (the menu bar, the
/// Dock, a floating panel) isn't one drag-to-snap moves, so it counts as no
/// window. Ruta's own windows count as none too.
public struct WindowServerHitTest: WindowHitTesting {
    private let ownPID: ProcessID

    /// A hit test that leaves out the current process's windows.
    public init() {
        ownPID = ProcessInfo.processInfo.processIdentifier
    }

    /// The ordinary app window a press at `point` lands on, if any.
    ///
    /// - Parameter point: In global display coordinates.
    @MainActor
    public func window(at point: CGPoint) -> WindowHit? {
        guard let primary = NSScreen.screens.first else { return nil }
        let appKitPoint = CoordinateConversion.appKitPoint(
            fromGlobal: point, primaryDisplayHeight: primary.frame.height)
        let number = NSWindow.windowNumber(at: appKitPoint, belowWindowWithWindowNumber: 0)
        guard let id = CGWindowID(exactly: number), id != kCGNullWindowID else { return nil }
        let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]] ?? []
        return info.first.flatMap { WindowHit(windowInfo: $0, excludingOwner: ownPID) }
    }
}

extension WindowHit {
    /// The window one `CGWindowListCopyWindowInfo` dictionary describes, if
    /// it's an ordinary app window (layer 0) owned by another process than
    /// `ownPID`. Nil when it isn't, or when a key it needs is missing.
    init?(windowInfo: [String: Any], excludingOwner ownPID: ProcessID) {
        guard let entry = WindowServerEntry(windowInfo: windowInfo), entry.layer == 0, entry.ownerPID != ownPID,
            let bounds = windowInfo[kCGWindowBounds as String] as? NSDictionary,
            let frame = CGRect(dictionaryRepresentation: bounds)
        else { return nil }
        // The window server's bounds are already in global display
        // coordinates, the same as Accessibility's frames.
        self.init(id: entry.id, owner: entry.ownerPID, frame: frame)
    }
}
