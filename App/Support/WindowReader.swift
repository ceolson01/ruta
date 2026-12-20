import AppKit
import SwiftUI

/// An invisible view that hands over the `NSWindow` it's placed in, for the
/// few things SwiftUI can't do to a window, such as moving one that's open.
///
/// Put it in a `.background`. It reports the window each time the view moves
/// into one. Hold the window in a ``WindowReference``: the window owns the
/// view hierarchy that keeps whoever stores it, so a strong reference would
/// keep both alive.
struct WindowReader: NSViewRepresentable {
    /// Receives the window.
    let onWindow: @MainActor (NSWindow) -> Void

    func makeNSView(context: Context) -> ReportingView {
        ReportingView(onWindow: onWindow)
    }

    /// Nothing to update: the view only reports its window.
    func updateNSView(_ view: ReportingView, context: Context) {}

    /// The AppKit view that notices when it's placed in a window.
    final class ReportingView: NSView {
        private let onWindow: @MainActor (NSWindow) -> Void

        init(onWindow: @escaping @MainActor (NSWindow) -> Void) {
            self.onWindow = onWindow
            super.init(frame: .zero)
        }

        /// Never made from an archive: SwiftUI creates it in code.
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                onWindow(window)
            }
        }
    }
}

/// A weak reference to a window, to keep in a view's `@State`.
@MainActor
final class WindowReference {
    /// The window, until it closes and is released.
    weak var window: NSWindow?
}
