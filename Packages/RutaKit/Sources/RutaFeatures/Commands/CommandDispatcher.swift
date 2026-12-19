import CoreGraphics
import RutaCore
import os

/// The single entry point for every ``RutaCommand``: hotkeys, menu items and
/// `ruta://` URLs all hand their commands to ``submit(_:)-(RutaCommand)``.
///
/// ## One at a time
/// Commands run strictly one after another, in the order they arrive. Each
/// command reads windows, plans, and moves them, and those steps suspend
/// while Accessibility answers; two quick key presses must never interleave
/// them, or the second would plan against windows the first is still moving.
/// So commands go into a ``SerialQueue``, and its one task runs each command
/// to the end before taking the next.
///
/// ## Fresh state
/// Every command reads what it needs through the ports when it runs: the
/// focused window, the displays, the eligible windows. Nothing about windows
/// is cached between commands, because Accessibility is the source of truth
/// and windows move all the time. The planners are built from the config as
/// it is at that moment, too. What the dispatcher does keep is its own
/// history (``UndoHistory``, ``RestoreFrames``, ``CycleTracker``), and each
/// of those checks it against the fresh frames before relying on it.
///
/// ## Outcomes
/// Every command ends in a ``CommandOutcome``, published through
/// ``results()`` for the app's feedback and logged to the `layout` category.
///
/// ## Lifecycle
/// Commands submitted before ``start()`` wait for it. ``stop()`` is final:
/// waiting commands are dropped, and later ones are ignored.
public final class CommandDispatcher {
    /// The most recent command's result, for diagnostics such as the debug
    /// dump. Nil until the first command finishes.
    ///
    /// Only for reporting: commands never consult it, since the windows may
    /// have moved since.
    public private(set) var lastResult: CommandResult?
    /// The most recent command that moved windows (its outcome is
    /// ``CommandOutcome/applied(_:)``), for diagnostics: it shows which
    /// layout Ruta last asked for, even after later commands did nothing.
    /// Only for reporting, like ``lastResult``.
    public private(set) var lastAppliedResult: CommandResult?

    private let windows: any WindowProviding
    private let mover: any WindowMoving
    private let screens: any ScreenProviding
    private let configuration: ConfigController
    private let marks: MarkedWindows

    private let queue = SerialQueue<Job>()
    private let broadcaster = AsyncBroadcaster<CommandResult>()
    private var cycle = CycleTracker()
    private var history = UndoHistory()
    private var restoreFrames = RestoreFrames()
    private let logger = Logger.ruta(.layout)

    /// What the queue holds: a command, or other work that must not overlap one.
    private enum Job: Sendable {
        case command(RutaCommand)
        case work(@MainActor @Sendable () async -> Void)
    }

    /// A dispatcher that reads and moves windows through these ports.
    ///
    /// - Parameters:
    ///   - windows: Reads the focused window, eligible windows and apps.
    ///   - mover: Applies layout plans.
    ///   - screens: Reads the display arrangement.
    ///   - configuration: Supplies the current config to each command.
    ///   - marks: The marked windows: toggled by commands, and tiled by
    ///     ``TileScope/marked``.
    public init(
        windows: any WindowProviding, mover: any WindowMoving, screens: any ScreenProviding,
        configuration: ConfigController, marks: MarkedWindows
    ) {
        self.windows = windows
        self.mover = mover
        self.screens = screens
        self.configuration = configuration
        self.marks = marks
    }

    /// Ends every ``results()`` stream.
    isolated deinit {
        broadcaster.finish()
    }

    // MARK: Lifecycle

    /// Starts running commands, beginning with any submitted earlier. Does
    /// nothing if already started or stopped.
    public func start() {
        queue.start { [weak self] job in
            await self?.run(job)
        }
    }

    /// Stops for good: see "Lifecycle" above.
    public func stop() {
        queue.stop()
    }

    // MARK: Submitting

    /// Queues `command`. It runs after every command submitted before it.
    ///
    /// Returns at once: the outcome arrives through ``results()``.
    public func submit(_ command: RutaCommand) {
        guard queue.submit(.command(command)) else {
            logger.notice("Ignoring \(command.identifier, privacy: .public): commands have stopped")
            return
        }
    }

    /// Queues `work` to run like a command: after every command submitted
    /// before it, before any submitted after it, and never alongside one.
    ///
    /// For work that reads windows and must see them settled, such as the
    /// debug dump: it then describes the windows after the commands before it
    /// have finished moving them.
    public func submit(_ work: @escaping @MainActor @Sendable () async -> Void) {
        guard queue.submit(.work(work)) else {
            logger.notice("Ignoring queued work: commands have stopped")
            return
        }
    }

    /// A new stream of every command's result from now on.
    public func results() -> AsyncStream<CommandResult> {
        broadcaster.stream()
    }

    // MARK: Running

    private func run(_ job: Job) async {
        switch job {
        case .command(let command): await run(command)
        case .work(let work): await work()
        }
    }

    private func run(_ command: RutaCommand) async {
        cycle.commandStarted(command)
        let outcome: CommandOutcome
        do {
            outcome = try await execute(command)
        } catch {
            outcome = error.outcome
        }
        log(outcome, of: command)
        let result = CommandResult(command: command, outcome: outcome)
        lastResult = result
        if case .applied = outcome {
            lastAppliedResult = result
        }
        broadcaster.yield(result)
    }

    private func execute(_ command: RutaCommand) async throws(CommandStop) -> CommandOutcome {
        switch command {
        case .snap(let action): try await snap(action, as: command)
        case .restore: try await restore()
        case .tile(let scope): try await tile(scope, as: command)
        case .toggleMark: try await toggleMark()
        case .clearMarks: try clearMarks()
        case .undoLayout: try await undo()
        }
    }

    // MARK: Commands

    /// Snaps the focused window; a repeat press cycles its size.
    private func snap(_ action: SnapAction, as command: RutaCommand) async throws(CommandStop) -> CommandOutcome {
        let window = try await focusedWindow()
        let layout = await screens.currentLayout()
        guard !layout.displays.isEmpty else { throw .nothingToDo(.noDisplays) }

        let config = configuration.config
        let planner = SnapPlanner(gaps: config.gaps, options: config.snap)
        let variantCount = planner.variantCount(for: action)
        let variant = cycle.variant(for: command, windowsAt: [window.id: window.frame]) % variantCount
        guard let target = planner.frame(for: action, variant: variant, window: window.frame, layout: layout) else {
            throw .nothingToDo(.actionNotApplicable(action))
        }

        let plan = LayoutPlan([Placement(windowID: window.id, frame: target)])
        let report = await apply(plan, to: [window])
        cycle.record(
            command, variant: variant, of: variantCount, leavingWindowsAt: Self.frames(of: [window], after: report))
        return .applied(AppliedLayout(plan: plan, report: report, variant: variant))
    }

    /// Puts the focused window back where it was before Ruta's latest
    /// streak of moves, and ends the streak.
    private func restore() async throws(CommandStop) -> CommandOutcome {
        let window = try await focusedWindow()
        guard let frame = restoreFrames.restoreFrame(for: window.id, at: window.frame) else {
            throw .nothingToDo(.noRestoreFrame)
        }
        let plan = LayoutPlan([Placement(windowID: window.id, frame: frame)])
        let report = await apply(plan, to: [window])
        restoreFrames.endStreak(for: window.id)
        return .applied(AppliedLayout(plan: plan, report: report))
    }

    /// Tiles the scope's windows into a smart grid; a repeat press cycles
    /// through the best grid shapes.
    private func tile(_ scope: TileScope, as command: RutaCommand) async throws(CommandStop) -> CommandOutcome {
        let config = configuration.config
        let context = try await readContext(for: scope)
        let target: TileTarget
        do {
            target = try ScopeResolver(config: config).resolve(scope, in: context, marked: marks.ids)
        } catch {
            throw .nothingToDo(error)
        }

        let planner = GridPlanner(options: config.grid, innerGap: config.gaps.inner)
        let variant = cycle.variant(for: command, windowsAt: Self.frames(of: target.windows))
        let tile = planner.plan(windows: target.windows, in: target.area, variant: variant, appOrder: target.appOrder)

        let report = await apply(tile.layout, to: target.windows)
        cycle.record(
            command, variant: tile.variant, of: tile.variantCount,
            leavingWindowsAt: Self.frames(of: target.windows, after: report))
        return .applied(AppliedLayout(plan: tile.layout, report: report, shape: tile.shape, variant: tile.variant))
    }

    /// Marks the focused window, or unmarks it.
    private func toggleMark() async throws(CommandStop) -> CommandOutcome {
        let window = try await focusedWindow()
        return .markChanged(window.id, isMarked: marks.toggle(window.id))
    }

    /// Unmarks every window.
    private func clearMarks() throws(CommandStop) -> CommandOutcome {
        let count = marks.count
        guard count > 0 else { throw .nothingToDo(.noMarkedWindows) }
        marks.clear()
        return .marksCleared(count: count)
    }

    /// Puts the windows of the newest remembered layout back where they were,
    /// skipping windows that have closed (or are minimized, or on another
    /// Space), then forgets that layout.
    ///
    /// Undo isn't itself remembered, so pressing it again steps further back.
    /// If Accessibility access is missing, the layout is kept for later.
    private func undo() async throws(CommandStop) -> CommandOutcome {
        guard let moves = history.last else { throw .nothingToDo(.nothingToUndo) }
        let current: [WindowSnapshot]
        do {
            current = try await windows.eligibleWindows(ownedBy: Set(moves.map(\.owner)))
        } catch {
            throw CommandStop(error)
        }
        history.removeLast()

        let currentByID = Self.byID(current)
        let remaining = moves.filter { currentByID[$0.window] != nil }
        guard !remaining.isEmpty else { throw .nothingToDo(.windowsGone) }
        let plan = LayoutPlan(remaining.map { Placement(windowID: $0.window, frame: $0.before) })
        let report = await apply(plan, to: remaining.compactMap { currentByID[$0.window] }, recordingUndo: false)
        return .applied(AppliedLayout(plan: plan, report: report))
    }

    // MARK: Reading

    /// The frontmost app's focused window, if Ruta may move it.
    private func focusedWindow() async throws(CommandStop) -> WindowSnapshot {
        let focused: WindowSnapshot?
        do {
            focused = try await windows.focusedWindow()
        } catch {
            throw CommandStop(error)
        }
        guard let focused else { throw .nothingToDo(.noFocusedWindow) }
        if let bundleID = focused.app.bundleID, configuration.config.ignoredBundleIDs.contains(bundleID) {
            throw .nothingToDo(.ignoredApp(bundleID))
        }
        logger.debug("Focused window \(focused.id.description, privacy: .public): \(focused.title, privacy: .private)")
        return focused
    }

    /// Everything ``ScopeResolver`` needs for `scope`, read fresh.
    ///
    /// For ``TileScope/frontmostApp`` only that app's windows are read, which
    /// spares asking every other app over Accessibility. If that app refuses
    /// Ruta's requests, the command is about it, so the refusal is the
    /// outcome; for the other scopes its windows are simply left out.
    private func readContext(for scope: TileScope) async throws(CommandStop) -> WindowContext {
        let frontmost = await windows.frontmostApplication()
        let focused: WindowSnapshot?
        do {
            focused = try await windows.focusedWindow()
        } catch .accessDenied where scope != .frontmostApp {
            focused = nil
        } catch {
            throw CommandStop(error)
        }

        let owners: Set<ProcessID>? = scope == .frontmostApp ? Set(frontmost.map { [$0.pid] } ?? []) : nil
        let eligible: [WindowSnapshot]
        do {
            eligible = try await windows.eligibleWindows(ownedBy: owners)
        } catch {
            throw CommandStop(error)
        }
        let layout = await screens.currentLayout()
        return WindowContext(frontmostApp: frontmost, focusedWindow: focused, eligibleWindows: eligible, layout: layout)
    }

    // MARK: Applying

    /// Applies `plan` to `windows` (as they were just read) and remembers the
    /// moves for restore and, unless `recordingUndo` is false, for undo.
    private func apply(
        _ plan: LayoutPlan, to windows: [WindowSnapshot], recordingUndo: Bool = true
    ) async
        -> ApplyReport
    {
        let report = await mover.apply(plan)
        let moves = WindowMove.moves(of: windows, in: report)
        if recordingUndo {
            history.record(moves)
        }
        restoreFrames.record(moves)
        return report
    }

    /// Each window's frame: where `report` says it ended up, or where it was
    /// if it didn't move.
    private static func frames(
        of windows: [WindowSnapshot], after report: ApplyReport = ApplyReport()
    )
        -> [WindowID: CGRect]
    {
        let actualFrames = report.actualFrames
        return byID(windows).mapValues { actualFrames[$0.id] ?? $0.frame }
    }

    /// `windows` keyed by ID. IDs are unique in any one reading; should a
    /// window appear twice, the first reading wins.
    private static func byID(_ windows: [WindowSnapshot]) -> [WindowID: WindowSnapshot] {
        Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: Logging

    private func log(_ outcome: CommandOutcome, of command: RutaCommand) {
        switch outcome.feedback {
        case .silent:
            logger.info("\(command.identifier, privacy: .public): \(outcome.description, privacy: .public)")
        case .alert, .requestAccess:
            logger.notice("\(command.identifier, privacy: .public): \(outcome.description, privacy: .public)")
        }
    }
}

/// Why a command stopped before applying anything. Thrown by the steps of
/// a command so each can bail out in one line; ``CommandDispatcher`` turns
/// it into the command's outcome.
private enum CommandStop: Error {
    case nothingToDo(NothingToDoReason)
    case needsAccessibility
    case accessDenied(RunningApplication)

    /// The stop a failed window query means.
    init(_ error: WindowQueryError) {
        switch error {
        case .accessibilityNotTrusted: self = .needsAccessibility
        case .accessDenied(let app): self = .accessDenied(app)
        }
    }

    var outcome: CommandOutcome {
        switch self {
        case .nothingToDo(let reason): .nothingToDo(reason)
        case .needsAccessibility: .needsAccessibility
        case .accessDenied(let app): .accessDenied(app)
        }
    }
}
