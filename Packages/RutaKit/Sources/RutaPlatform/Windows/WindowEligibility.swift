import ApplicationServices
import CoreGraphics
import RutaCore

/// The facts about one window that decide whether Ruta lays it out, read
/// from Accessibility as plain values.
///
/// Keeping the reading (``init(reading:)``) apart from the decision
/// (``eligibility(onScreen:)``) means the decision is a pure function that
/// tests can exercise without Accessibility.
struct WindowAttributes: Hashable, Sendable {
    /// Nil when the element has no window number, which happens for some
    /// non-window elements that apps list among their windows.
    var windowID: WindowID?
    /// `AXStandardWindow` for ordinary windows; dialogs, panels, sheets and
    /// floating windows use other subroles.
    var subrole: String?
    var isMinimized: Bool
    var isFullScreen: Bool
    var title: String
    /// In global display coordinates. Nil if the window reports no position or size.
    var frame: CGRect?
}

/// A window that passed the eligibility check, with the values a
/// ``WindowSnapshot`` needs, no longer optional.
struct EligibleWindow: Hashable, Sendable {
    let id: WindowID
    let title: String
    let frame: CGRect
}

/// Whether Ruta may lay out a window, and if not, why.
///
/// The reason is logged, and the debug dump lists it (``SkippedWindow``), so
/// "why didn't this window tile?" has an answer.
enum WindowEligibility: Hashable, Sendable {
    case eligible(EligibleWindow)
    case ineligible(Reason)

    enum Reason: String, Hashable, Sendable {
        /// A dialog, panel, sheet or other special window.
        case notStandardWindow = "not a standard window"
        case minimized
        /// Full-screen windows have a Space of their own; moving them makes no sense.
        case fullScreen = "full screen"
        /// Without a window number Ruta can't identify the window later.
        case noWindowID = "no window number"
        /// On another Space, or not drawn for some other reason.
        case notOnScreen = "not on the current Space"
        case noFrame = "no position or size"
    }
}

extension WindowAttributes {
    /// The subrole of an ordinary document or app window.
    static let standardWindowSubrole: String = kAXStandardWindowSubrole

    /// Decides whether Ruta lays this window out.
    ///
    /// The checks run in a fixed order, so a window that fails several
    /// reports the most telling reason: a minimized window, for example, is
    /// also off screen, but "minimized" is the useful answer.
    ///
    /// - Parameter onScreen: The windows Quartz draws on the current Space.
    ///   Checking against it is what restricts layouts to the current Space.
    func eligibility(onScreen: OnScreenWindows) -> WindowEligibility {
        guard subrole == Self.standardWindowSubrole else { return .ineligible(.notStandardWindow) }
        guard !isMinimized else { return .ineligible(.minimized) }
        guard !isFullScreen else { return .ineligible(.fullScreen) }
        guard let windowID else { return .ineligible(.noWindowID) }
        guard onScreen.contains(windowID) else { return .ineligible(.notOnScreen) }
        guard let frame else { return .ineligible(.noFrame) }
        return .eligible(EligibleWindow(id: windowID, title: title, frame: frame))
    }
}

extension WindowAttributes {
    /// Reads a window element's attributes.
    ///
    /// Attributes the window doesn't have read as nil (or false, or an empty
    /// title), because their absence is itself an answer. A missing window
    /// number is treated the same way. Failures that mean the window or its
    /// app is gone or hung are thrown, so the caller can skip the window or
    /// stop talking to the app.
    @AXActor
    init(reading window: AXElement) throws(AXFailure) {
        self.init(
            windowID: try Self.windowID(of: window),
            subrole: try window.value(of: .subrole),
            isMinimized: try window.value(of: .minimized) ?? false,
            isFullScreen: try window.value(of: .fullScreen) ?? false,
            title: try window.value(of: .title) ?? "",
            frame: try window.frame()
        )
    }

    @AXActor
    private static func windowID(of window: AXElement) throws(AXFailure) -> WindowID? {
        do {
            return try window.windowID()
        } catch {
            guard error.scope == .attribute else { throw error }
            return nil
        }
    }
}
