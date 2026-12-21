import Foundation
import RutaCore

/// What came of one command: ``CommandDispatcher`` publishes one for every
/// command it runs.
public struct CommandResult: Hashable, Sendable {
    /// The command that ran.
    public let command: RutaCommand
    /// What happened.
    public let outcome: CommandOutcome

    /// The result of running `command`.
    public init(command: RutaCommand, outcome: CommandOutcome) {
        self.command = command
        self.outcome = outcome
    }
}

/// What happened when a command ran.
///
/// Every command ends in exactly one of these, so the app can give feedback
/// (see ``feedback``) and the log can say why a key press seemed to do
/// nothing.
public enum CommandOutcome: Hashable, Sendable {
    /// Ruta applied a layout. Some windows may not have moved; see
    /// ``AppliedLayout/movedEveryWindow`` and the summary.
    case applied(AppliedLayout)
    /// The focused window was marked (`isMarked` true) or unmarked.
    case markChanged(WindowID, isMarked: Bool)
    /// Every mark was removed. `count` is how many there were, at least 1.
    case marksCleared(count: Int)
    /// The command had nothing to act on, and nothing changed.
    case nothingToDo(NothingToDoReason)
    /// Ruta has no Accessibility access, so it can't read or move any window.
    case needsAccessibility
    /// Accessibility is allowed for some apps only, and the app this command
    /// is about refuses Ruta's requests.
    case accessDenied(RunningApplication)

    /// How the user should hear about this outcome.
    ///
    /// A command that did what was asked stays quiet: the windows moving is
    /// the feedback. One that did nothing, or only part of it, alerts, so a
    /// key press never fails silently. Missing access asks for it, since that
    /// is the one problem the user can fix right away.
    ///
    /// The one quiet "nothing to do" is a drop skipped because the window
    /// was resized since its press
    /// (``NothingToDoReason/windowBeingResized``). Most often the press was
    /// the user resizing the window by an edge, so they never asked for a
    /// snap; otherwise the window has a newer size the user gave it since,
    /// and keeps it. Either way it's as they left it, with nothing to tell
    /// them.
    public var feedback: UserFeedback {
        switch self {
        case .applied(let layout): layout.movedEveryWindow ? .silent : .alert
        case .markChanged, .marksCleared: .silent
        case .nothingToDo(.windowBeingResized): .silent
        case .nothingToDo, .accessDenied: .alert
        case .needsAccessibility: .requestAccess
        }
    }
}

extension CommandOutcome: CustomStringConvertible {
    /// A one-line summary for the log. It names windows by ID only, never by
    /// title, so it can be logged publicly.
    public var description: String {
        switch self {
        case .applied(let layout): "applied: \(layout)"
        case .markChanged(let id, let isMarked): isMarked ? "marked \(id)" : "unmarked \(id)"
        case .marksCleared(let count): "cleared \(count) marks"
        case .nothingToDo(let reason): "nothing to do: \(reason)"
        case .needsAccessibility: "needs Accessibility access"
        case .accessDenied(let app): "\(app.bundleID ?? app.name) refused Accessibility access"
        }
    }
}

/// How the app should let the user know a command's outcome.
public enum UserFeedback: Hashable, Sendable {
    /// Nothing: the command did what was asked.
    case silent
    /// A short alert, such as the system beep: the command did nothing, or
    /// only part of what was asked.
    case alert
    /// Ask the user for Accessibility access, which every command needs.
    case requestAccess
}

/// A layout Ruta applied: where it asked each window to go, and what happened.
///
/// A window in the plan that the report says nothing about counts as not
/// moved, in ``movedEveryWindow`` and in the summary (``description``):
/// nothing says it moved, so neither may claim it did. The mover reports
/// every window it's given, so this only happens through a bug in Ruta.
public struct AppliedLayout: Hashable, Sendable {
    /// Where each window was asked to go.
    public let plan: LayoutPlan
    /// Where each window ended up, or why it couldn't move. Apps can refuse
    /// an exact size, so an actual frame can differ from the plan's.
    public let report: ApplyReport
    /// The grid shape, for a tile command; nil for every other command.
    public let shape: GridShape?
    /// Which variant a repeat press reached: 0 on the first press, then 1,
    /// 2… as the same hotkey cycles. Always 0 for commands that don't cycle.
    public let variant: Int

    /// A layout that placed `plan`, with what happened in `report`.
    public init(plan: LayoutPlan, report: ApplyReport, shape: GridShape? = nil, variant: Int = 0) {
        self.plan = plan
        self.report = report
        self.shape = shape
        self.variant = variant
    }

    /// The windows that couldn't be moved, and why.
    public var failures: [WindowID: WindowMoveFailure] {
        report.outcomes.compactMapValues { outcome in
            if case .failed(let failure) = outcome { failure } else { nil }
        }
    }

    /// Whether every window in the plan moved: none failed, and the report
    /// has an outcome for each.
    public var movedEveryWindow: Bool {
        plan.placements.allSatisfy { placement in
            if case .placed = report.outcomes[placement.windowID] { true } else { false }
        }
    }
}

extension AppliedLayout: CustomStringConvertible {
    /// For example "moved 4 of 6 windows (2×3, variant 1); window#42
    /// appUnresponsive; window#57 notReported". Every window in the plan
    /// that didn't move is named, ordered by ID, with its failure, or
    /// `notReported` when the report has nothing on it.
    public var description: String {
        var notMoved: [(id: WindowID, reason: String)] = []
        for placement in plan.placements {
            switch report.outcomes[placement.windowID] {
            case .placed: continue
            case .failed(let failure): notMoved.append((placement.windowID, "\(failure)"))
            case nil: notMoved.append((placement.windowID, "notReported"))
            }
        }
        let total = plan.placements.count
        var text = "moved \(total - notMoved.count) of \(total) windows"
        if let shape {
            text += " (\(shape), variant \(variant))"
        } else if variant > 0 {
            text += " (variant \(variant))"
        }
        for window in notMoved.sorted(by: { $0.id.rawValue < $1.id.rawValue }) {
            text += "; \(window.id) \(window.reason)"
        }
        return text
    }
}

/// Why a command had nothing to do.
///
/// It's an `Error` so the steps of a command can throw it to stop early; to
/// callers it's simply a reason, reported in ``CommandOutcome/nothingToDo(_:)``.
public enum NothingToDoReason: Error, Hashable, Sendable {
    /// No regular app is in front.
    case noFrontmostApp
    /// The frontmost app has no focused window that Ruta may move: none at
    /// all, or a panel, sheet, minimized or full-screen window.
    case noFocusedWindow
    /// A snap aimed at one window (a ``WindowSnapRequest``) found it closed,
    /// or no longer a window Ruta may move: minimized, full screen, or in an
    /// app that stopped answering or refuses Ruta's requests.
    case windowGone
    /// A window dropped on a snap zone (a ``WindowSnapRequest``) was resized
    /// since its press: the press's request to give it its own size back
    /// found it another size than at the press
    /// (``RestoreSizeOutcome/beingResized``). Most often the press was
    /// never a drag but a resize by an edge; a resize during a later press,
    /// by the app, or a zoom counts too. Snapping it now would undo that
    /// size, so it's left at the user's latest size, with no feedback (see
    /// ``CommandOutcome/feedback``, and "A drop that was a resize" in
    /// ``CommandDispatcher``).
    case windowBeingResized
    /// The window belongs to an app the user told Ruta to leave alone
    /// (``RutaConfig/ignoredBundleIDs``). Holds its bundle identifier.
    case ignoredApp(String)
    /// The snap action doesn't apply here, such as "next display" with one
    /// display.
    case actionNotApplicable(SnapAction)
    /// A tile command names a group that no longer exists.
    case unknownGroup(AppGroup.ID)
    /// Tile marked windows, or clear marks, with no windows marked.
    case noMarkedWindows
    /// The tile scope has no eligible windows on the target display.
    case noWindowsInScope
    /// No display is connected.
    case noDisplays
    /// The screen-edge gaps leave no room on the display.
    case noUsableArea
    /// Undo with no layout to undo.
    case nothingToUndo
    /// Undo, but no window of any remembered layout can be read right now:
    /// they're minimized, on another Space, in an app that isn't responding,
    /// or closed. The layouts are kept, so undo works once the windows are
    /// back.
    case windowsUnavailable
    /// Undo, but every window of every remembered layout has been moved
    /// since (by hand, or by macOS when a display went away), or closed along
    /// with its app. Those layouts are forgotten.
    case windowsMovedOrClosed
    /// Restore, but Ruta hasn't moved the window since it was last placed by
    /// hand (or since the last restore), so there's nowhere to go back to.
    case noRestoreFrame
}

extension NothingToDoReason: CustomStringConvertible {
    /// A short phrase for the log.
    public var description: String {
        switch self {
        case .noFrontmostApp: "no app is in front"
        case .noFocusedWindow: "no focused window Ruta may move"
        case .windowGone: "the window closed or can't be moved"
        case .windowBeingResized: "the window was resized since its press, so the drop would undo that"
        case .ignoredApp(let bundleID): "\(bundleID) is ignored"
        case .actionNotApplicable(let action): "\(action.rawValue) doesn't apply here"
        case .unknownGroup(let id): "no group \(id.uuidString)"
        case .noMarkedWindows: "no windows are marked"
        case .noWindowsInScope: "no eligible windows in scope on the display"
        case .noDisplays: "no display is connected"
        case .noUsableArea: "the screen-edge gaps leave no room"
        case .nothingToUndo: "no layout to undo"
        case .windowsUnavailable: "the windows to undo are minimized, on another Space, not responding or closed"
        case .windowsMovedOrClosed: "the windows to undo have moved or closed since"
        case .noRestoreFrame: "no frame to restore"
        }
    }
}
