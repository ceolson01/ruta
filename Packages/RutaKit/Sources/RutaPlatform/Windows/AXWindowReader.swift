import RutaCore
import os

private let log = Logger.ruta(.ax)
private let signposter = OSSignposter.ruta(.ax)

/// Reads other apps' windows through Accessibility, one app at a time.
///
/// Every read runs on ``AXActor``, which is serial, so apps are read one
/// after another. A hung app costs at most one process-wide messaging
/// timeout (``AXElement/messagingTimeout``) before it's skipped: the
/// first call that times out rules out the whole app (``AXFailure/Scope``).
/// Nothing is cached: each call asks the apps again, because Accessibility
/// is the source of truth and windows change between commands.
///
/// Every read also keeps the windows it skipped, with why. Only the debug
/// dump shows them (``survey(of:hidden:frontmostPID:)``), but they cost
/// nothing next to the Accessibility calls that found them, and one path
/// for both means the dump shows exactly what a command sees.
///
/// Each app's read is a signpost interval (`ax` category), named for the app
/// and closed with what it found, so a recording shows which app was slow.
struct AXWindowReader: Sendable {
    /// Reads the focused window of `app`. A failure is logged and reported
    /// in the result; ``FocusedWindowReading/focusedWindow()`` decides what
    /// it means for the query.
    @AXActor
    func focusedWindow(of app: RunningApplication) -> FocusedWindowReading {
        signposter.withInterval("Read focused window", app.signpostDetail) {
            readFocusedWindow(of: app)
        } summary: {
            $0.signpostSummary
        }
    }

    @AXActor
    private func readFocusedWindow(of app: RunningApplication) -> FocusedWindowReading {
        let onScreen = WindowServer.onScreenWindows()
        let owner = AXElement.application(pid: app.pid)
        do {
            guard let window = try owner.value(of: .focusedWindow) else { return .read(nil) }
            let attributes = try WindowAttributes(reading: window)
            switch attributes.eligibility(onScreen: onScreen) {
            case .eligible(let eligible):
                return .read(
                    WindowSnapshot(
                        id: eligible.id, app: app, title: eligible.title, frame: eligible.frame, isFocused: true))
            case .ineligible(let reason):
                log.debug(
                    """
                    The focused window of \(app.name, privacy: .public) isn't eligible: \
                    \(reason.rawValue, privacy: .public)
                    """)
                return .read(nil)
            }
        } catch {
            logUnreadable(app, error)
            return .failed(app, error)
        }
    }

    /// The eligible windows of each app, front to back.
    ///
    /// An app that can't be read is logged and left out (see
    /// ``WindowQueryMerge/snapshots(from:stackedBy:)``).
    ///
    /// - Parameters:
    ///   - apps: The apps to read, already filtered to regular, visible apps.
    ///   - frontmostPID: The frontmost app. Its focused window is marked
    ///     ``WindowSnapshot/isFocused``.
    @AXActor
    func eligibleWindows(of apps: [RunningApplication], frontmostPID: ProcessID?) -> [WindowSnapshot] {
        let onScreen = WindowServer.onScreenWindows()
        let readings = read(apps, frontmostPID: frontmostPID, onScreen: onScreen)
        return WindowQueryMerge.snapshots(from: readings, stackedBy: onScreen)
    }

    /// The same read as ``eligibleWindows(of:frontmostPID:)``, keeping what
    /// it left out, for the debug dump.
    ///
    /// - Parameter hidden: Apps not read because the user hid them, listed
    ///   as skipped.
    @AXActor
    func survey(
        of apps: [RunningApplication], hidden: [RunningApplication], frontmostPID: ProcessID?
    ) -> WindowSurvey {
        let onScreen = WindowServer.onScreenWindows()
        let readings = read(apps, frontmostPID: frontmostPID, onScreen: onScreen)
        return WindowQueryMerge.survey(from: readings, hidden: hidden, stackedBy: onScreen)
    }

    /// Reads every app in `apps`, the frontmost one's focused window too.
    ///
    /// - Parameter onScreen: Read once, before the apps, so every app is
    ///   checked against the same picture of the current Space.
    @AXActor
    private func read(
        _ apps: [RunningApplication], frontmostPID: ProcessID?, onScreen: OnScreenWindows
    ) -> [ApplicationWindows] {
        apps.map { app in
            windows(of: app, readingFocus: app.pid == frontmostPID, onScreen: onScreen)
        }
    }

    /// Reads one app's windows, sorted into eligible and skipped, and its
    /// focused window if asked.
    @AXActor
    private func windows(
        of app: RunningApplication,
        readingFocus: Bool,
        onScreen: OnScreenWindows
    ) -> ApplicationWindows {
        signposter.withInterval("Read windows", app.signpostDetail) {
            readWindows(of: app, readingFocus: readingFocus, onScreen: onScreen)
        } summary: {
            $0.signpostSummary
        }
    }

    @AXActor
    private func readWindows(
        of app: RunningApplication,
        readingFocus: Bool,
        onScreen: OnScreenWindows
    ) -> ApplicationWindows {
        let owner = AXElement.application(pid: app.pid)
        do {
            let elements = try owner.value(of: .windows) ?? []
            var eligible: [EligibleWindow] = []
            var skipped: [SkippedWindow] = []
            for element in elements {
                switch try check(element, of: app, onScreen: onScreen) {
                case .eligible(let window): eligible.append(window)
                case .skipped(let window): skipped.append(window)
                }
            }
            let focusedWindowID = readingFocus ? try focusedWindowID(of: owner) : nil
            return .read(app, windows: eligible, focusedWindowID: focusedWindowID, skipped: skipped)
        } catch {
            logUnreadable(app, error)
            return .failed(app, error)
        }
    }

    /// One window, read and checked.
    private enum CheckedWindow {
        /// Ruta may lay it out.
        case eligible(EligibleWindow)
        /// Ruta leaves it out, for the reason given: ineligible, or closed
        /// while it was being read.
        case skipped(SkippedWindow)
    }

    /// Reads one window and checks it. Throws only failures that rule out
    /// the whole app.
    @AXActor
    private func check(
        _ element: AXElement,
        of app: RunningApplication,
        onScreen: OnScreenWindows
    ) throws(AXFailure) -> CheckedWindow {
        let attributes: WindowAttributes
        do {
            attributes = try WindowAttributes(reading: element)
        } catch {
            guard error.scope != .application else { throw error }
            log.debug(
                "Skipped a window of \(app.name, privacy: .public): \(error, privacy: .public)")
            return .skipped(SkippedWindow(unreadable: error, of: app))
        }
        switch attributes.eligibility(onScreen: onScreen) {
        case .eligible(let window):
            return .eligible(window)
        case .ineligible(let reason):
            log.debug(
                """
                Skipped window "\(attributes.title, privacy: .private)" of \(app.name, privacy: .public): \
                \(reason.rawValue, privacy: .public)
                """)
            return .skipped(SkippedWindow(attributes, of: app, ineligibleBecause: reason))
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
            \(failure, privacy: .public)
            """)
    }
}

// MARK: Signpost messages

extension RunningApplication {
    /// The app in a signpost: its name and process, which the mover's
    /// intervals give alone (it knows windows' processes, not their apps).
    fileprivate var signpostDetail: String {
        "\(name) (pid \(pid))"
    }
}

extension FocusedWindowReading {
    /// How the read went, for its signpost.
    fileprivate var signpostSummary: String {
        switch self {
        case .read(.some): "eligible"
        case .read(.none): "none, or not eligible"
        case .failed(_, let failure): "failed: \(failure)"
        }
    }
}

extension ApplicationWindows {
    /// How the read went, for its signpost.
    fileprivate var signpostSummary: String {
        switch self {
        case .read(_, let windows, _, let skipped): "\(windows.count) eligible, \(skipped.count) skipped"
        case .failed(_, let failure): "failed: \(failure)"
        }
    }
}
