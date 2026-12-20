import RutaCore

/// Every window a full query looked at, sorted into the ones Ruta may lay
/// out and the ones it left out, with why: the debug dump's answer to "why
/// didn't this window tile?" (see ``AXWindowService/surveyWindows()``).
///
/// A diagnostic, not part of ``WindowProviding``: no use case needs to know
/// about windows it can't move, and keeping them off the port keeps every
/// fake and every caller simpler. The survey comes from the same reading as
/// ``AXWindowService/eligibleWindows(ownedBy:)``, so ``windows`` is exactly
/// what a command sees, and every window the query read is in one list or
/// the other.
public struct WindowSurvey: Hashable, Sendable {
    /// The eligible windows on the current Space, front to back.
    public let windows: [WindowSnapshot]
    /// Windows Ruta read and left out, app by app in AppKit's order, each
    /// app's in the order Accessibility lists them.
    public let skippedWindows: [SkippedWindow]
    /// Apps whose windows Ruta didn't read at all: hidden ones first, then
    /// ones that couldn't be read, each in AppKit's order.
    ///
    /// Apps that aren't regular (menu bar extras, background agents) and
    /// Ruta itself aren't listed: they're dropped before anything is read
    /// (see ``WorkspaceSnapshot``), so they never have windows to lay out.
    public let skippedApps: [SkippedApplication]
}

/// A window Ruta read and left out of its layouts, and why.
public struct SkippedWindow: Hashable, Sendable {
    /// Why Ruta left a window out. All but ``unreadable(_:)`` come from the
    /// eligibility check (`WindowEligibility`), in its order of precedence:
    /// a window failing several checks reports the most telling one.
    public enum Reason: Hashable, Sendable {
        /// A dialog, panel, sheet or other special window.
        case notStandardWindow
        /// In the Dock.
        case minimized
        /// Full screen, on a Space of its own.
        case fullScreen
        /// It has no window number, so Ruta couldn't find it again.
        case noWindowID
        /// Not drawn on the current Space: on another Space, most often.
        case notOnScreen
        /// It reports no position or size.
        case noFrame
        /// Reading it failed, most often because it closed meanwhile. The
        /// failure is Accessibility's.
        case unreadable(AXFailure)
    }

    /// The app that owns the window.
    public let app: RunningApplication
    /// The window's number; nil when it has none, or couldn't be read.
    public let id: WindowID?
    /// The window's title, possibly empty; nil when it couldn't be read.
    public let title: String?
    /// Why Ruta left it out.
    public let reason: Reason
}

extension SkippedWindow {
    /// A window that was read and failed the eligibility check.
    init(
        _ attributes: WindowAttributes, of app: RunningApplication, ineligibleBecause reason: WindowEligibility.Reason
    ) {
        self.init(app: app, id: attributes.windowID, title: attributes.title, reason: Reason(reason))
    }

    /// A window whose attributes couldn't be read.
    init(unreadable failure: AXFailure, of app: RunningApplication) {
        self.init(app: app, id: nil, title: nil, reason: .unreadable(failure))
    }
}

extension SkippedWindow.Reason {
    /// The same reason the eligibility check gave. A switch, so a new
    /// eligibility reason can't be added without deciding how it's shown.
    init(_ reason: WindowEligibility.Reason) {
        self =
            switch reason {
            case .notStandardWindow: .notStandardWindow
            case .minimized: .minimized
            case .fullScreen: .fullScreen
            case .noWindowID: .noWindowID
            case .notOnScreen: .notOnScreen
            case .noFrame: .noFrame
            }
    }
}

/// An app whose windows Ruta didn't read at all, and why.
public struct SkippedApplication: Hashable, Sendable {
    /// Why Ruta didn't read the app's windows.
    public enum Reason: Hashable, Sendable {
        /// The user hid it (⌘H), so none of its windows are on screen.
        case hidden
        /// Accessibility failed for the whole app: it refuses Ruta (access
        /// allowed for some apps only), didn't answer in time, or quit.
        case unreadable(AXFailure)
    }

    /// The app.
    public let app: RunningApplication
    /// Why its windows weren't read.
    public let reason: Reason
}
