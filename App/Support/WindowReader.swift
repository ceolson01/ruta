import AppKit
import SwiftUI

/// An invisible view that hands over the `NSWindow` it's placed in, for the
/// few things SwiftUI can't do to a window, such as moving one that's open.
///
/// Put it in a `.background`. It reports the window each time the view moves
/// into one, and, if asked, once more when that window first appears on
/// screen. Hold the window in a ``WindowReference``: the window owns the
/// view hierarchy that keeps whoever stores it, so a strong reference would
/// keep both alive.
///
/// ## Why "first shown" is its own moment
/// SwiftUI puts the view in its window before it shows the window, and only
/// places the window (centred, say) as it shows it. A window moved when it's
/// first reported is moved back. So code that positions a window waits for
/// `onFirstShow`, which follows the window's occlusion state: the first time
/// any part of it is visible, SwiftUI has placed it.
struct WindowReader: NSViewRepresentable {
    /// Receives the window as soon as the view is in it.
    let onWindow: @MainActor (NSWindow) -> Void
    /// Receives the window the first time it's visible on screen.
    var onFirstShow: (@MainActor (NSWindow) -> Void)?

    func makeNSView(context: Context) -> ReportingView {
        ReportingView(onWindow: onWindow, onFirstShow: onFirstShow)
    }

    /// Nothing to update: the view only reports its window.
    func updateNSView(_ view: ReportingView, context: Context) {}

    /// The AppKit view that notices when it's placed in a window, and when
    /// that window first shows.
    final class ReportingView: NSView {
        private let onWindow: @MainActor (NSWindow) -> Void
        private let onFirstShow: (@MainActor (NSWindow) -> Void)?
        /// Watches the window's occlusion state until it first shows.
        private var occlusionObserver: (any NSObjectProtocol)?

        init(onWindow: @escaping @MainActor (NSWindow) -> Void, onFirstShow: (@MainActor (NSWindow) -> Void)?) {
            self.onWindow = onWindow
            self.onFirstShow = onFirstShow
            super.init(frame: .zero)
        }

        /// Never made from an archive: SwiftUI creates it in code.
        required init?(coder: NSCoder) { nil }

        isolated deinit {
            stopWatchingOcclusion()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopWatchingOcclusion()
            guard let window else { return }
            onWindow(window)
            guard onFirstShow != nil else { return }
            if window.occlusionState.contains(.visible) {
                reportFirstShow(of: window)
                return
            }
            occlusionObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
            ) { [weak self] _ in
                // Posted on the main queue, as requested above.
                MainActor.assumeIsolated { self?.occlusionChanged() }
            }
        }

        private func occlusionChanged() {
            guard let window, window.occlusionState.contains(.visible) else { return }
            reportFirstShow(of: window)
        }

        /// Reports the first show once: later occlusion changes (the window
        /// covered and uncovered) are not a first show.
        private func reportFirstShow(of window: NSWindow) {
            stopWatchingOcclusion()
            onFirstShow?(window)
        }

        private func stopWatchingOcclusion() {
            if let occlusionObserver {
                NotificationCenter.default.removeObserver(occlusionObserver)
            }
            occlusionObserver = nil
        }
    }
}

/// A weak reference to a window, to keep in a view's `@State`.
@MainActor
final class WindowReference {
    /// The window, until it closes and is released.
    weak var window: NSWindow?
}
