import CoreGraphics
import RutaCore
import os

private let log = Logger.ruta(.ax)

/// The steps that move one window to a target frame and report where it
/// actually ended up.
///
/// Generic over ``AXAttributeAccessing`` so tests can check the order of the
/// steps against a fake window that behaves like a stubborn real one.
enum WindowMove {
    /// Moves `window` to `target` and returns the frame it actually took.
    ///
    /// The steps, and why each one exists:
    ///
    /// 1. **Size.** macOS keeps a window inside the display it's on. Setting
    ///    the position first, with the window still at its old size, can push
    ///    part of it past the destination display's edge, and macOS then
    ///    nudges the position to compensate. Shrinking first avoids that.
    /// 2. **Position.** Now the window fits where it's going.
    /// 3. **Size again.** macOS also clamps a size to the display the window
    ///    is on *at that moment*. When the window moves to a larger display,
    ///    step 1 was clamped to the old, smaller one; this applies the full
    ///    size on the new one.
    /// 4. **Read back.** Apps may refuse part of a size, so the result is
    ///    read rather than assumed.
    /// 5. **Re-center if short.** A window smaller than its target (a
    ///    terminal sized in character cells, a minimum size) is centered in
    ///    it; see ``WindowFit``. The frame is then read again.
    ///
    /// A refused size is not a failure: the window still moves, at the size
    /// its app allows. A refused position, a closed window, or a hung app is.
    ///
    /// - Throws: The ``AXFailure`` that stopped the move.
    @AXActor
    static func move(_ window: some AXAttributeAccessing, to target: CGRect) throws(AXFailure) -> CGRect {
        try requestSize(target.size, of: window)
        try window.set(.position, to: target.origin)
        try requestSize(target.size, of: window)

        var landed = try currentFrame(of: window)
        if WindowFit.fallsShort(landed.size, of: target) {
            try window.set(.position, to: WindowFit.origin(for: landed.size, centeredIn: target))
            landed = try currentFrame(of: window)
        }
        return landed
    }

    /// Moves each placement's window, in order, and reports each outcome.
    ///
    /// Once a failure shows the app is hung or permission is gone, the
    /// remaining windows fail with it without being tried: each attempt would
    /// only wait out another messaging timeout.
    ///
    /// - Parameter windows: The app's windows by number. A placement whose
    ///   window isn't here closed after the plan was made.
    @AXActor
    static func move<Window: AXAttributeAccessing>(
        _ placements: [Placement],
        resolvedIn windows: [WindowID: Window]
    ) -> [WindowID: ApplyReport.Outcome] {
        var outcomes: [WindowID: ApplyReport.Outcome] = [:]
        var appFailure: AXFailure?
        for placement in placements {
            if let appFailure {
                outcomes[placement.windowID] = .failed(appFailure.moveFailure)
                continue
            }
            guard let window = windows[placement.windowID] else {
                outcomes[placement.windowID] = .failed(.windowGone)
                continue
            }
            do {
                outcomes[placement.windowID] = .placed(actualFrame: try move(window, to: placement.frame))
            } catch {
                log.info(
                    """
                    Couldn't move \(placement.windowID.description, privacy: .public): \
                    \(String(describing: error), privacy: .public)
                    """)
                outcomes[placement.windowID] = .failed(error.moveFailure)
                if error.scope == .application { appFailure = error }
            }
        }
        return outcomes
    }

    /// Sets the size, treating a refusal as an answer rather than an error.
    /// Windows with a fixed size reject size changes outright.
    @AXActor
    private static func requestSize(_ size: CGSize, of window: some AXAttributeAccessing) throws(AXFailure) {
        do {
            try window.set(.size, to: size)
        } catch {
            guard error.scope == .attribute else { throw error }
            log.debug(
                "A window refused size \(size.width, privacy: .public)×\(size.height, privacy: .public): \(String(describing: error), privacy: .public)"
            )
        }
    }

    /// The window's frame. A window that reports no frame can't be placed,
    /// so that's a failure.
    @AXActor
    private static func currentFrame(of window: some AXAttributeAccessing) throws(AXFailure) -> CGRect {
        guard let frame = try window.frame() else { throw .unsupported }
        return frame
    }
}
