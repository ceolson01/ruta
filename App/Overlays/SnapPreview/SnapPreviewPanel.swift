import AppKit
import SwiftUI

/// The window drag-to-snap's preview is drawn in: a transparent panel the
/// size of one display, which the pointer and the keyboard pass straight
/// through.
///
/// ## Never in the way
/// - **No focus.** It can't become the key or main window, and it's a
///   non-activating panel, so showing it never takes focus from the app
///   whose window is being dragged, nor activates Ruta.
/// - **No clicks.** `ignoresMouseEvents` lets every click and drag through
///   to the windows below. The window server's hit test passes over it too,
///   so it's never mistaken for the window a press lands on.
/// - **Nowhere else.** Ruta has no Dock icon or app switcher entry, and the
///   panel is left out of Mission Control (`.transient`) and the Command-`
///   window cycle (`.ignoresCycle`).
/// - **Every Space.** It joins whichever Space is active, and sits beside
///   full-screen apps, so it shows wherever the window is being dragged.
///
/// ## Just below the dragged window
/// The panel sits on the ordinary window level, and ``show(below:)`` orders
/// it directly below the window being dragged: above every other window, so
/// the preview is plain to see, and under the dragged window, so the window
/// stays on top and the preview shows where it will land.
final class SnapPreviewPanel: NSPanel {
    /// An empty panel showing `content`. ``show(below:)`` puts it on screen.
    init(content: some View) {
        // `.nonactivatingPanel` must be in the style mask from the start:
        // adding it later doesn't change how the window server treats it.
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .normal
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        ignoresMouseEvents = true
        // Ruta is never the active app while a window is dragged, and the
        // preview must not vanish because of that.
        hidesOnDeactivate = false
        // The controller keeps one panel for every drag.
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        // The preview draws its own soft edge; a window shadow would outline
        // the whole display.
        hasShadow = false
        // The view animates the preview itself.
        animationBehavior = .none
        isExcludedFromWindowsMenu = true

        let hostingView = NSHostingView(rootView: content)
        // The panel takes the display's size, whatever the view would like.
        hostingView.sizingOptions = []
        // No safe area: the view must start at the very top of the display.
        // The tile's frame is measured from the display's top-left corner,
        // but on a built-in display with a notch, a window that covers the
        // menu bar can be given a top safe-area inset as tall as the notch,
        // and SwiftUI lays its content out below one. The tile would then
        // sit that much lower than where the window will land.
        hostingView.safeAreaRegions = []
        contentView = hostingView
    }

    /// Never the key window: it takes no typing.
    override var canBecomeKey: Bool { false }

    /// Never the main window: it's a transient overlay, not a document.
    override var canBecomeMain: Bool { false }

    /// Puts the panel on screen directly below the window numbered
    /// `windowNumber`, which may belong to any app.
    ///
    /// It's first ordered to the front of its level without activating
    /// Ruta, so that if the window is gone by now the preview still shows,
    /// in front, rather than not at all.
    func show(below windowNumber: Int) {
        orderFrontRegardless()
        order(.below, relativeTo: windowNumber)
    }
}
