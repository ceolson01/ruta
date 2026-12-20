import AppKit
import Observation
import RutaCore
import RutaFeatures
import SwiftUI

/// Shows drag-to-snap's preview: follows ``DragToSnap/preview`` and draws it
/// in a ``SnapPreviewPanel`` on the display the window will snap on.
///
/// ## The panel
/// One panel, made on first use and kept, covers the whole display the
/// preview is on, and the tile is drawn inside it at the window's future
/// frame. Moving between zones on one display then only moves the tile, so
/// SwiftUI can animate it. The panel moves only when the preview goes to
/// another display, and is ordered out once the tile has faded away.
///
/// ## Lifecycle
/// Call ``start()`` once at launch and ``stop()`` when quitting; both are
/// idempotent.
final class SnapPreviewController {
    private let dragToSnap: DragToSnap
    private let model = SnapPreviewModel()
    /// Made on first use, so a Mac that never drags a window to a zone never
    /// makes a window for it.
    private lazy var panel = SnapPreviewPanel(content: SnapPreviewView(model: model))
    /// The display the panel covers while it's on screen, fading out
    /// included; nil while it's ordered out.
    private var shownDisplay: DisplayID?
    /// Counts the times the preview was hidden or shown, so a fade-out that
    /// finishes after the preview came back doesn't order the panel out.
    private var generation = 0
    /// Follows the preview while started.
    private var updates: Task<Void, Never>?

    /// How the tile appears, moves between zones, and disappears: quick and
    /// soft, so it keeps up with the pointer without feeling abrupt.
    private static let appear = Animation.smooth(duration: 0.18)
    private static let move = Animation.smooth(duration: 0.22)
    private static let disappear = Animation.smooth(duration: 0.15)

    /// A controller that draws `dragToSnap`'s preview once started.
    init(dragToSnap: DragToSnap) {
        self.dragToSnap = dragToSnap
    }

    /// Stops following the preview, so a released controller leaves no task
    /// behind.
    isolated deinit {
        updates?.cancel()
    }

    /// Starts drawing the preview. Does nothing if already started.
    func start() {
        guard updates == nil else { return }
        let dragToSnap = dragToSnap
        updates = Task { [weak self] in
            // Observations yields the current preview first, then every change.
            for await preview in Observations({ dragToSnap.preview }) {
                guard !Task.isCancelled else { return }
                self?.show(preview)
            }
        }
    }

    /// Stops drawing the preview, and hides it at once.
    func stop() {
        updates?.cancel()
        updates = nil
        generation += 1
        model.isVisible = false
        if shownDisplay != nil {
            panel.orderOut(nil)
            shownDisplay = nil
        }
    }

    // MARK: Showing

    /// Shows `preview`, or hides the preview when it's nil.
    private func show(_ preview: SnapPreview?) {
        guard let preview, let primary = NSScreen.screens.first else {
            hide()
            return
        }
        generation += 1
        let display = preview.display
        // The panel covers the display, so the tile's place in it is the
        // frame measured from the display's top-left corner.
        let tile = SnapPreviewModel.Tile(
            rect: preview.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY), zone: preview.zone)

        if shownDisplay == display.id {
            // On screen on this display, maybe fading out: glide to the new
            // zone and stay.
            withAnimation(Self.move) {
                model.tile = tile
                model.isVisible = true
            }
            return
        }

        // Appearing, or going to another display: put the panel on the
        // display and the tile in place at once, then fade the tile in.
        var placeAtOnce = Transaction()
        placeAtOnce.disablesAnimations = true
        withTransaction(placeAtOnce) {
            model.isVisible = false
            model.tile = tile
        }
        panel.setFrame(
            CoordinateConversion.appKitRect(fromGlobal: display.frame, primaryDisplayHeight: primary.frame.height),
            display: false)
        shownDisplay = display.id
        panel.show(below: Int(preview.window.rawValue))
        withAnimation(Self.appear) {
            model.isVisible = true
        }
    }

    /// Fades the tile out, then orders the panel out, unless the preview
    /// comes back first.
    private func hide() {
        guard model.isVisible else { return }
        generation += 1
        let hiding = generation
        withAnimation(Self.disappear) {
            model.isVisible = false
        } completion: { [weak self] in
            guard let self, self.generation == hiding else { return }
            self.panel.orderOut(nil)
            self.shownDisplay = nil
        }
    }
}
