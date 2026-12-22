import AppKit
import RutaCore
import RutaFeatures
import os

/// Sends the user to Accessibility settings and keeps the onboarding window
/// in view beside System Settings while they follow its steps.
///
/// System Settings comes to the front when it opens, and would cover the
/// steps the user is following. So the onboarding window floats above other
/// apps' windows (see `RutaApp`), and this moves it next to System Settings'
/// window. On a display without room beside it, it goes against the
/// display's edge, over as little of System Settings as possible
/// (`BesidePlacement`). That leaves the + button visible, because it sits at
/// the bottom-left of the list.
///
/// ## Finding System Settings' window without polling
/// Its window is read from the window list (``SystemSettingsWindow``) at
/// three moments only:
/// - when the onboarding window opens, in case System Settings is already
///   on screen (the user may be halfway through, say after restarting Ruta);
/// - right after opening the pane, when System Settings is already on
///   screen;
/// - otherwise whenever System Settings becomes the active app, an
///   `.applicationActivated` event from the system event source, until its
///   window is there.
///
/// ## When System Settings isn't open yet
/// Then its window appears about a second after it becomes active, and
/// nothing says when: that takes Accessibility, which is what the user is
/// here to allow. Left in the middle, the floating onboarding window would
/// cover the window as it opens. So it moves aside first, to the edge of the
/// display (``BesidePlacement/originAside(for:within:gap:)``).
@MainActor
final class SystemSettingsCompanion {
    private let events: any SystemEventSource
    private let accessibility: AccessibilityStatus
    /// Waits for System Settings to become active. One at a time: opening
    /// the pane again replaces it.
    private var pendingPlacement: Task<Void, Never>?
    private let logger = Logger.ruta(.app)

    /// - Parameters:
    ///   - events: Reports when System Settings becomes the active app.
    ///   - accessibility: Asks for access where the system still allows it.
    init(events: any SystemEventSource, accessibility: AccessibilityStatus) {
        self.events = events
        self.accessibility = accessibility
    }

    /// Stops waiting, so a released companion leaves no task behind.
    isolated deinit {
        pendingPlacement?.cancel()
    }

    /// Opens Accessibility settings and moves `window` beside System
    /// Settings' window once it's on screen.
    ///
    /// Until then `window` waits at the edge of its display. The wait ends
    /// once it stands beside System Settings, when the user moves it
    /// themselves, or when this is called again. It holds `window` weakly,
    /// so a window closed in the meantime is simply left alone.
    ///
    /// - Parameter window: The onboarding window. Nil only opens the pane.
    func openSettings(movingBeside window: NSWindow?) {
        pendingPlacement?.cancel()
        pendingPlacement = nil
        // Subscribe before opening, so System Settings can't become active
        // before anyone is listening.
        let events = events.events()
        AccessibilitySettings.open(requestingAccessWith: accessibility)
        guard let window else { return }
        if Self.move(window) { return }

        Self.moveAside(window)
        let waitingPlace = window.frame
        pendingPlacement = Task { [weak window, logger] in
            for await event in events {
                guard case .applicationActivated(let pid) = event, SystemSettingsWindow.isSystemSettings(pid) else {
                    continue
                }
                // Where the user puts it is better than any guess.
                guard let window, window.frame == waitingPlace else { return }
                if Self.move(window) { return }
                logger.debug("System Settings has no window on screen yet; onboarding stays aside")
            }
        }
    }

    /// Moves `window` beside System Settings' window if it's on screen, and
    /// otherwise leaves it where it is. For the onboarding window as it
    /// opens, so it never opens over a dialog the user is in the middle of.
    func moveBesideSystemSettings(_ window: NSWindow) {
        Self.move(window)
    }

    /// Moves `window` beside System Settings' window, animated. Returns
    /// false, changing nothing, when System Settings has no window on screen.
    @discardableResult
    private static func move(_ window: NSWindow) -> Bool {
        guard let anchor = SystemSettingsWindow.frame(),
            let screen = ScreenLookup.screen(showingMostOf: anchor)
        else { return false }
        return move(window, on: screen) { frame, area in
            BesidePlacement.origin(for: frame.size, beside: anchor, within: area, gap: Theme.Spacing.md)
        }
    }

    /// Moves `window` to the edge of the display it's on, animated, out of
    /// the way of a window about to open in the middle.
    private static func moveAside(_ window: NSWindow) {
        guard let screen = window.screen else { return }
        move(window, on: screen) { frame, area in
            BesidePlacement.originAside(for: frame, within: area, gap: Theme.Spacing.md)
        }
    }

    /// Moves `window`, animated, to the origin `place` picks for it, given
    /// its frame and the visible area of `screen`, all in global display
    /// coordinates. Returns false when there's no display to measure from.
    @discardableResult
    private static func move(
        _ window: NSWindow, on screen: NSScreen, to place: (_ frame: CGRect, _ area: CGRect) -> CGPoint
    ) -> Bool {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return false }
        let area = CoordinateConversion.globalRect(fromAppKit: screen.visibleFrame, primaryDisplayHeight: primaryHeight)
        let current = CoordinateConversion.globalRect(fromAppKit: window.frame, primaryDisplayHeight: primaryHeight)
        let frame = CoordinateConversion.appKitRect(
            fromGlobal: CGRect(origin: place(current, area), size: current.size), primaryDisplayHeight: primaryHeight)
        window.setFrame(frame, display: true, animate: true)
        return true
    }
}
