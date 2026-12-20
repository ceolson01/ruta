#if DEBUG
    import CoreGraphics
    import Foundation
    import RutaCore
    import RutaFeatures
    import RutaPlatform

    /// Everything Ruta sees at one moment, as written to
    /// `~/Library/Logs/Ruta/windows.json` by `<scheme>://debug/dump`.
    ///
    /// The end-to-end tests read this file to check layouts, so its shape is a
    /// contract: `docs/debug-dump.md` describes every field. Change both
    /// together, and bump ``schemaVersion`` when a change would break a reader.
    ///
    /// Debug builds only: the dump contains window titles, which can be private.
    struct DebugDump: Encodable {
        /// The version of this format.
        let schemaVersion = 1
        /// When the dump was written.
        let writtenAt: Date
        /// `none`, `someApps` or `allApps`.
        let accessibility: String
        /// Every connected display, left to right (ties top to bottom).
        let displays: [DisplayInfo]
        /// The frontmost regular app, if any.
        let frontmostApp: AppInfo?
        /// The focused window, if it's eligible for Ruta to move.
        let focusedWindowID: UInt32?
        /// Eligible windows on the current Space, front to back.
        let windows: [WindowInfo]
        /// Windows Ruta read and left out, with why.
        let skippedWindows: [SkippedWindowInfo]
        /// Apps whose windows Ruta didn't read, with why.
        let skippedApps: [SkippedAppInfo]
        /// Marked windows, in mark order.
        let markedWindowIDs: [UInt32]
        /// The most recent command and what came of it.
        let lastCommand: CommandInfo?
        /// The most recent layout Ruta applied, even if commands since did nothing.
        let lastLayout: LayoutInfo?

        /// A rectangle in global display coordinates: origin at the top-left of
        /// the primary display, y growing downward.
        struct Rect: Encodable {
            let x: CGFloat
            let y: CGFloat
            let width: CGFloat
            let height: CGFloat

            /// The rect's origin and size.
            init(_ rect: CGRect) {
                x = rect.minX
                y = rect.minY
                width = rect.width
                height = rect.height
            }
        }

        /// One display. `visibleFrame` leaves out the menu bar and the Dock.
        struct DisplayInfo: Encodable {
            let id: UInt32
            let name: String
            let isPrimary: Bool
            let frame: Rect
            let visibleFrame: Rect

            init(_ display: Display) {
                id = display.id.rawValue
                name = display.name
                isPrimary = display.isPrimary
                frame = Rect(display.frame)
                visibleFrame = Rect(display.visibleFrame)
            }
        }

        /// A running app. `bundleID` is absent for the rare app without one.
        struct AppInfo: Encodable {
            let pid: Int32
            let bundleID: String?
            let name: String

            init(_ app: RunningApplication) {
                pid = app.pid
                bundleID = app.bundleID
                name = app.name
            }
        }

        /// An eligible window. `id` is its `CGWindowID`, the same number the
        /// marks and placements use.
        struct WindowInfo: Encodable {
            let id: UInt32
            let app: AppInfo
            let title: String
            let frame: Rect
            let isFocused: Bool

            init(_ window: WindowSnapshot) {
                id = window.id.rawValue
                app = AppInfo(window.app)
                title = window.title
                frame = Rect(window.frame)
                isFocused = window.isFocused
            }
        }

        /// A window Ruta left out. `id` is absent for a window without a
        /// number, and `id` and `title` both for one that couldn't be read.
        struct SkippedWindowInfo: Encodable {
            let app: AppInfo
            let id: UInt32?
            let title: String?
            /// See `docs/debug-dump.md` for the reasons.
            let reason: String
            /// What Accessibility said, for `unreadable`.
            let failure: String?

            init(_ window: SkippedWindow) {
                app = AppInfo(window.app)
                id = window.id?.rawValue
                title = window.title
                reason =
                    switch window.reason {
                    case .notStandardWindow: "notStandardWindow"
                    case .minimized: "minimized"
                    case .fullScreen: "fullScreen"
                    case .noWindowID: "noWindowID"
                    case .notOnScreen: "notOnScreen"
                    case .noFrame: "noFrame"
                    case .unreadable: "unreadable"
                    }
                failure =
                    if case .unreadable(let axFailure) = window.reason { String(describing: axFailure) } else { nil }
            }
        }

        /// An app whose windows Ruta didn't read.
        struct SkippedAppInfo: Encodable {
            let app: AppInfo
            /// `hidden` or `unreadable`.
            let reason: String
            /// What Accessibility said, for `unreadable`.
            let failure: String?

            init(_ skipped: SkippedApplication) {
                app = AppInfo(skipped.app)
                switch skipped.reason {
                case .hidden:
                    reason = "hidden"
                    failure = nil
                case .unreadable(let axFailure):
                    reason = "unreadable"
                    failure = String(describing: axFailure)
                }
            }
        }

        /// A command and what came of it.
        struct CommandInfo: Encodable {
            /// The command's identifier, as in `ruta://run?command=`.
            let command: String
            /// Its parameters, such as `group` or `apps`.
            let parameters: [String: String]
            /// The kind of outcome: see `docs/debug-dump.md`.
            let outcome: String
            /// The outcome as the log states it.
            let summary: String

            init(_ result: CommandResult) {
                command = result.command.identifier
                parameters = result.command.dumpParameters
                summary = result.outcome.description
                outcome =
                    switch result.outcome {
                    case .applied: "applied"
                    case .markChanged: "markChanged"
                    case .marksCleared: "marksCleared"
                    case .nothingToDo: "nothingToDo"
                    case .needsAccessibility: "needsAccessibility"
                    case .accessDenied: "accessDenied"
                    }
            }
        }

        /// A layout Ruta applied, window by window.
        struct LayoutInfo: Encodable {
            /// The identifier of the command that applied it.
            let command: String
            /// That command's parameters.
            let parameters: [String: String]
            /// The grid's shape; absent for a snap.
            let shape: Shape?
            /// Which variant of the shape (0 unless the command was repeated).
            let variant: Int
            /// One per window, in the plan's slot order.
            let placements: [PlacementInfo]

            /// The layout in `result`, or nil if `result` didn't apply one.
            init?(_ result: CommandResult) {
                guard case .applied(let layout) = result.outcome else { return nil }
                command = result.command.identifier
                parameters = result.command.dumpParameters
                shape = layout.shape.map { Shape(rows: $0.rows, columns: $0.columns) }
                variant = layout.variant
                placements = layout.plan.placements.map { placement in
                    PlacementInfo(placement, outcome: layout.report.outcomes[placement.windowID])
                }
            }
        }

        /// A grid's rows and columns.
        struct Shape: Encodable {
            let rows: Int
            let columns: Int
        }

        /// Where one window was meant to go, and where it went.
        struct PlacementInfo: Encodable {
            let windowID: UInt32
            /// Where Ruta asked the window to go.
            let target: Rect
            /// Where it ended up, if it moved.
            let actualFrame: Rect?
            /// Why it didn't move, if it didn't.
            let failure: String?

            init(_ placement: Placement, outcome: ApplyReport.Outcome?) {
                windowID = placement.windowID.rawValue
                target = Rect(placement.frame)
                switch outcome {
                case .placed(let frame):
                    actualFrame = Rect(frame)
                    failure = nil
                case .failed(let reason):
                    actualFrame = nil
                    failure = String(describing: reason)
                case nil:
                    actualFrame = nil
                    failure = "notReported"
                }
            }
        }
    }

    extension RutaCommand {
        /// The command's URL parameters as a dictionary. Each name appears at
        /// most once, since the parser rejects repeats.
        fileprivate var dumpParameters: [String: String] {
            Dictionary(parameters.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
        }
    }

    extension AccessibilityAccess {
        /// The name the debug dump uses.
        fileprivate var dumpName: String {
            switch self {
            case .none: "none"
            case .someApps: "someApps"
            case .allApps: "allApps"
            }
        }
    }

    extension DebugDump {
        /// Reads everything fresh: through the ports, and the windows through
        /// the Accessibility service's survey, which also says what it skipped.
        ///
        /// Read errors don't stop the dump: ``accessibility`` already says when
        /// Ruta can't read windows, and the dump is most useful exactly then.
        static func capture(
            windows: AXWindowService, screens: any ScreenProviding, permissions: any AccessibilityAuthorizing,
            marks: MarkedWindows, lastResult: CommandResult?, lastAppliedResult: CommandResult?
        ) async -> DebugDump {
            let access = permissions.access
            let layout = await screens.currentLayout()
            let frontmost = await windows.frontmostApplication()
            let focused = try? await windows.focusedWindow()
            let survey = try? await windows.surveyWindows()
            return DebugDump(
                writtenAt: Date(), accessibility: access.dumpName, displays: layout.displays.map(DisplayInfo.init),
                frontmostApp: frontmost.map(AppInfo.init), focusedWindowID: focused?.id.rawValue,
                windows: (survey?.windows ?? []).map(WindowInfo.init),
                skippedWindows: (survey?.skippedWindows ?? []).map(SkippedWindowInfo.init),
                skippedApps: (survey?.skippedApps ?? []).map(SkippedAppInfo.init),
                markedWindowIDs: marks.ids.map(\.rawValue), lastCommand: lastResult.map(CommandInfo.init),
                lastLayout: lastAppliedResult.flatMap(LayoutInfo.init))
        }
    }
#endif
