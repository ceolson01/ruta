import RutaCore
import os

private let log = Logger.ruta(.ax)

/// Reads other apps' windows through Accessibility, one app at a time.
///
/// Every read runs on ``AXActor``, which is serial, so apps are read one
/// after another. A hung app costs at most a messaging timeout before it's
/// skipped. Nothing is cached: each call asks the apps again, because
/// Accessibility is the source of truth and windows change between commands.
struct AXWindowReader: Sendable {
    /// How long one Accessibility call may wait for an app.
    /// See ``AXElement/windowOwner(pid:messagingTimeout:)``.
    let messagingTimeout: Float

    /// The focused window of `app`, if it's eligible for layout.
    ///
    /// Returns nil when the app has no focused window, the window isn't
    /// eligible, or the app couldn't be read (that failure is logged).
    ///
    /// - Throws: ``WindowQueryError/accessibilityNotTrusted`` if Ruta lost
    ///   Accessibility permission.
    @AXActor
    func focusedWindow(of app: RunningApplication) throws(WindowQueryError) -> WindowSnapshot? {
        let onScreen = WindowServer.onScreenWindows()
        do {
            let owner = try AXElement.windowOwner(pid: app.pid, messagingTimeout: messagingTimeout)
            guard let window = try owner.value(of: .focusedWindow) else { return nil }
            let attributes = try WindowAttributes(reading: window)
            switch attributes.eligibility(onScreen: onScreen) {
            case .eligible(let eligible):
                return WindowSnapshot(
                    id: eligible.id, app: app, title: eligible.title, frame: eligible.frame, isFocused: true)
            case .ineligible(let reason):
                log.debug(
                    """
                    The focused window of \(app.name, privacy: .public) isn't eligible: \
                    \(reason.rawValue, privacy: .public)
                    """)
                return nil
            }
        } catch .notTrusted {
            throw .accessibilityNotTrusted
        } catch {
            logUnreadable(app, error)
            return nil
        }
    }

    /// The eligible windows of each app, front to back.
    ///
    /// - Parameters:
    ///   - apps: The apps to read, already filtered to regular, visible apps.
    ///   - frontmostPID: The frontmost app. Its focused window is marked
    ///     ``WindowSnapshot/isFocused``.
    /// - Throws: ``WindowQueryError/accessibilityNotTrusted`` if Ruta lost
    ///   Accessibility permission during the query.
    @AXActor
    func eligibleWindows(
        of apps: [RunningApplication],
        frontmostPID: ProcessID?
    ) throws(WindowQueryError) -> [WindowSnapshot] {
        // Read once, before the apps, so every app is checked against the
        // same picture of the current Space.
        let onScreen = WindowServer.onScreenWindows()
        let readings = apps.map { app in
            windows(of: app, readingFocus: app.pid == frontmostPID, onScreen: onScreen)
        }
        return try WindowQueryMerge.snapshots(from: readings, stackedBy: onScreen)
    }

    /// Reads one app's eligible windows, and its focused window if asked.
    @AXActor
    private func windows(
        of app: RunningApplication,
        readingFocus: Bool,
        onScreen: OnScreenWindows
    ) -> ApplicationWindows {
        do {
            let owner = try AXElement.windowOwner(pid: app.pid, messagingTimeout: messagingTimeout)
            let elements = try owner.value(of: .windows) ?? []
            var eligible: [EligibleWindow] = []
            for element in elements {
                if let window = try eligibleWindow(element, of: app, onScreen: onScreen) {
                    eligible.append(window)
                }
            }
            let focusedWindowID = readingFocus ? try focusedWindowID(of: owner) : nil
            return .read(app, windows: eligible, focusedWindowID: focusedWindowID)
        } catch {
            logUnreadable(app, error)
            return .failed(app, error)
        }
    }

    /// Reads one window and checks it. Returns nil for an ineligible window
    /// or one that closed while it was being read. Throws only failures that
    /// rule out the whole app.
    @AXActor
    private func eligibleWindow(
        _ element: AXElement,
        of app: RunningApplication,
        onScreen: OnScreenWindows
    ) throws(AXFailure) -> EligibleWindow? {
        let attributes: WindowAttributes
        do {
            attributes = try WindowAttributes(reading: element)
        } catch {
            guard error.scope != .application else { throw error }
            log.debug(
                "Skipped a window of \(app.name, privacy: .public): \(String(describing: error), privacy: .public)")
            return nil
        }
        switch attributes.eligibility(onScreen: onScreen) {
        case .eligible(let window):
            return window
        case .ineligible(let reason):
            log.debug(
                """
                Skipped window "\(attributes.title, privacy: .private)" of \(app.name, privacy: .public): \
                \(reason.rawValue, privacy: .public)
                """)
            return nil
        }
    }

    /// The window number of the app's focused window. A focused window
    /// without a number just isn't marked, so only app-wide failures throw.
    @AXActor
    private func focusedWindowID(of owner: AXElement) throws(AXFailure) -> WindowID? {
        do {
            return try owner.value(of: .focusedWindow)?.windowID()
        } catch {
            guard error.scope == .application else { return nil }
            throw error
        }
    }

    private func logUnreadable(_ app: RunningApplication, _ failure: AXFailure) {
        log.info(
            """
            Couldn't read the windows of \(app.name, privacy: .public) (pid \(app.pid)): \
            \(String(describing: failure), privacy: .public)
            """)
    }
}
