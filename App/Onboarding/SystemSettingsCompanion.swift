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
/// - otherwise when System Settings next becomes the active app, an
///   `.applicationActivated` event from the system event source.
///
/// If its window isn't on screen even then (on a cold launch it can still be
/// opening), the onboarding window stays where it is. Nothing retries. The
/// window floats, so the steps are still in view.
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
    /// The wait ends at the next time System Settings becomes active, or
    /// when this is called again. It holds `window` weakly, so a window
    /// closed in the meantime is simply left alone.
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

        pendingPlacement = Task { [weak window, logger] in
            for await event in events {
                guard case .applicationActivated(let pid) = event, SystemSettingsWindow.isSystemSettings(pid) else {
                    continue
                }
                if let window, !Self.move(window) {
                    logger.debug("System Settings has no window on screen yet; onboarding stays put")
                }
                return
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
            let primary = NSScreen.screens.first,
            let screen = ScreenLookup.screen(showingMostOf: anchor)
        else { return false }

        let primaryHeight = primary.frame.height
        let area = CoordinateConversion.globalRect(fromAppKit: screen.visibleFrame, primaryDisplayHeight: primaryHeight)
        let size = window.frame.size
        let origin = BesidePlacement.origin(for: size, beside: anchor, within: area, gap: Theme.Spacing.md)
        let frame = CoordinateConversion.appKitRect(
            fromGlobal: CGRect(origin: origin, size: size), primaryDisplayHeight: primaryHeight)
        window.setFrame(frame, display: true, animate: true)
        return true
    }
}
