import ApplicationServices
import CoreGraphics
import RutaCore

// The only private API Ruta uses lives in this file.
//
// `_AXUIElementGetWindow` returns the Quartz window number (CGWindowID) behind
// an Accessibility window element. It's the only reliable way to give a window
// a stable identity: AXUIElement references aren't stable between calls, and
// window titles change. Marked windows, undo and cycling all depend on it.
// Window managers such as yabai and AeroSpace use it too. If Apple ever
// removes it, the symbol lookup fails at link time, not silently at run time.

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

extension AXElement {
    /// The window number of this window element.
    @AXActor
    public func windowID() throws(AXFailure) -> WindowID {
        var windowID: CGWindowID = 0
        let error = _AXUIElementGetWindow(raw, &windowID)
        guard error == .success else { throw AXFailure(error) }
        guard windowID != 0 else { throw .unsupported }
        return WindowID(rawValue: windowID)
    }
}
