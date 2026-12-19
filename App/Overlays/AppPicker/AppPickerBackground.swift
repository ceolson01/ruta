import AppKit
import SwiftUI

/// The picker's translucent, rounded backdrop: whatever is behind the panel
/// shows through, blurred, as it does behind Spotlight.
///
/// An `NSVisualEffectView` rather than SwiftUI's `Material`, for two
/// reasons:
/// - `state = .active`. Ruta is never the active app while the picker
///   shows, and a backdrop that follows the window's active state would draw
///   in its dimmed, inactive look.
/// - `maskImage`. The window server blurs what's behind the window, and it
///   clips that blur to the effect view's mask image, not to SwiftUI clip
///   shapes. The mask gives the blur rounded corners, and the panel's
///   shadow follows them too.
struct AppPickerBackground: NSViewRepresentable {
    /// The radius of the rounded corners. The content on top clips and
    /// outlines itself with the same radius.
    static let cornerRadius: CGFloat = 16

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.maskImage = Self.mask
        return view
    }

    /// Nothing to update: every setting is fixed when the view is made.
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}

    /// A rounded rectangle that stretches to any size. Only the middle
    /// stretches (`capInsets`), so the corners keep their radius.
    private static var mask: NSImage {
        let radius = cornerRadius
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

#Preview("Backdrop") {
    AppPickerBackground()
        .frame(width: 240, height: 160)
        .padding()
}
