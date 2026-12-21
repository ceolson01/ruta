import CoreGraphics
import RutaCore
import os

/// The single entry point for every ``RutaCommand``: hotkeys, menu items and
/// `ruta://` URLs all hand their commands to ``submit(_:)-(RutaCommand)``.
/// A window dropped on a snap zone arrives as a ``WindowSnapRequest``
/// through ``submit(_:)-(WindowSnapRequest)`` and runs like a snap command.
/// A window Ruta snapped or tiled that the user drags away arrives as a
/// ``RestoreSizeRequest`` through ``restoreSize(_:isLatestPress:answer:)``:
/// it gets its own size back, as part of the user's drag rather than as a
/// command, so it publishes no result and isn't remembered. The caller
/// hears back how it went (``RestoreSizeOutcome``).
///
/// ## One at a time
/// Commands run strictly one after another, in the order they arrive. Each
/// command reads windows, plans, and moves them, and those steps suspend
/// while Accessibility answers; two quick key presses must never interleave
/// them, or the second would plan against windows the first is still moving.
/// So commands go into a ``SerialQueue``, and its one task runs each command
/// to the end before taking the next.
///
/// Drops and size restores go in the same queue, in the order they arrive
/// too. A drop is queued the moment the button comes up on a zone, so a
/// hotkey pressed after the release runs after the drop, as it would after
/// another key press. Once queued, a drop runs in its turn, even if the
/// user has pressed the mouse button again by then. The one thing that
/// skips it is its press's size request finding the window resized since
/// the press: see "A drop that was a resize".
///
/// ## A drop that was a resize
/// Drag-to-snap takes a press for a drag when its window moves, and
/// resizing a window by its left or top edge moves it too. Most apps report
/// the resize with the move, and drag-to-snap lets the press go. An app
/// that reports the move first passes for a drag, and a user pulling the
/// window's left edge to the screen's left edge lets go on a zone. That
/// drop must leave the window as the user left it.
///
/// Drag-to-snap can't always tell in time, but the dispatcher can, for a
/// window Ruta placed: such a window asks for its own size back as the drag
/// gets going (``RestoreSizeRequest``), and that request reads the window.
/// Another size than at the press means the window was resized since
/// (``RestoreSizeOutcome/beingResized``). The dispatcher remembers that
/// press, and the drop that ends it, which carries the press number
/// (``WindowSnapRequest/press``), skips itself: it ends in
/// ``NothingToDoReason/windowBeingResized``, logged, with no feedback.
///
/// The skip comes before anything else, ``CycleTracker`` included. The
/// user never asked for that snap, or has changed the window since, so it
/// mustn't end another hotkey's cycle the way a command does: a hotkey
/// pressed before the drop and again after it cycles on (½ to ⅔), as if the
/// drop never came. Its result is published and kept as ``lastResult`` all
/// the same, as every command's is, so the log and the debug dump show what
/// became of the drop.
///
/// The rule: the verdict comes from the window as the request reads it
/// when it runs, so any change of size since the press, up to that moment,
/// skips that press's drop. Usually that's the press's own edge resize, but
/// a resize during a later press counts too, as do the app resizing the
/// window itself and a zoom. That's the right outcome: the change came
/// after the press, and the older drop, applied now, would undo it. Skipped,
/// the window stays at the user's latest size.
///
/// Ruta's own moves are the exception, and are told apart first. A command
/// that moved the window since the press (a hotkey, say) recorded that
/// move, so the frame at the press is no longer where Ruta's latest streak
/// of moves left the window, and the request declines for that before it
/// compares sizes. That decline, like the others, says nothing about
/// whether the press was a drag, so its drop snaps the window as usual.
///
/// A window with no size to get back asks for nothing, so its drop is
/// drag-to-snap's call alone, which ends a drag on any resize of the window
/// it hears of.
///
/// The queue is what makes this exact. Drag-to-snap queues a press's size
/// request while the drag is under way, and the request is in the queue
/// when ``restoreSize(_:isLatestPress:answer:)`` returns; the drop is
/// queued later, when the button comes up. So the request always runs
/// first, and its verdict is known by the time the drop runs, however long
/// a slow command held both. The drop never waits for the answer, so it
/// keeps its place ahead of anything the user does after letting go. A
/// request held up until the user has pressed again still reads the window
/// and follows the rule above; all it leaves out is giving the size back.
///
/// Only the latest such press is remembered, so the memory never grows.
/// That's all a drop needs: the next press can't start until the button is
/// up, and by then this press's drop is queued, so no later press's request
/// runs before it. When a drop runs, the latest press found being resized
/// is its own, or an earlier one, whose drop has run already or was never
/// asked for.
///
/// ## Fresh state
/// Every command reads what it needs through the ports when it runs: the
/// focused window, the displays, the eligible windows. Nothing about windows
/// is cached between commands, because Accessibility is the source of truth
/// and windows move all the time. The planners are built from the config as
/// it is at that moment, too. What the dispatcher does keep is its own
/// history (``UndoHistory``, ``RestoreFrames``, ``CycleTracker``), and each
/// of those checks a window's fresh frame against where Ruta left it before
/// relying on it, so a window moved by anyone else since is never yanked
/// back.
///
/// ## Outcomes
/// Every command ends in a ``CommandOutcome``, published through
/// ``results()`` for the app's feedback and logged to the `layout` category.
///
/// ## Signposts
/// Every job is an interval in Instruments' Points of Interest, opened when
/// it's queued and closed with its outcome when it's done. So a recording
/// shows the time the user waited, behind a slow job ahead of it included,
/// and the Accessibility intervals inside show where the running time went.
/// See ``OSSignposter/rutaPointsOfInterest``.
///
/// ## Lifecycle
/// Commands submitted before ``start()`` wait for it. ``stop()`` is final:
/// waiting commands are dropped, and later ones are ignored. A size restore
/// dropped that way, or asked for after the stop, is never answered: Ruta is
/// quitting, so there's no drag left to tell.
public final class CommandDispatcher {
    /// The most recent command's result, for diagnostics such as the debug
    /// dump. Nil until the first command finishes. A drop counts as its
    /// snap command, even one skipped because its window was resized since
    /// its press (see "A drop that was a resize" above).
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

    private let queue = SerialQueue<QueuedJob>()
    private let broadcaster = AsyncBroadcaster<CommandResult>()
    private var cycle = CycleTracker()
    private var history = UndoHistory()
    private var restoreFrames = RestoreFrames()
    /// The latest press of the mouse button whose ``RestoreSizeRequest``
    /// found the window resized since the press
    /// (``RestoreSizeOutcome/beingResized``). The drop that ends that
    /// press, if any, leaves the window be: see "A drop that was a resize"
    /// above, which also says why one press is enough.
    private var latestPressBeingResized: Int?
    private let logger = Logger.ruta(.layout)
    private let signposter = OSSignposter.rutaPointsOfInterest

    /// What the queue holds: a command, a window dropped on a snap zone, a
    /// window dragged away getting its size back, or other work that must
    /// not overlap one.
    private enum Job: Sendable {
        case command(RutaCommand)
        case windowSnap(WindowSnapRequest)
        /// `isLatestPress` says whether the request's drag is still the
        /// user's latest; `answer` is called with how it went, once the job
        /// has run.
        case restoreSize(
            RestoreSizeRequest, isLatestPress: @MainActor @Sendable (Int) -> Bool,
            answer: @MainActor @Sendable (RestoreSizeOutcome) -> Void)
        /// `name` says what the work is, in signposts.
        case work(name: String, @MainActor @Sendable () async -> Void)

        /// The job's interval name in Instruments: what kind of job it is.
        var signpostName: StaticString {
            switch self {
            case .command: "Command"
            case .windowSnap: "Drop"
            case .restoreSize: "Restore size"
            case .work: "Queued work"
            }
        }

        /// What the interval opens with: which command, or which window.
        /// Window IDs only, never titles, so it can be public.
        var signpostDetail: String {
            switch self {
            case .command(let command): command.identifier
            case .windowSnap(let request): "\(request.action.rawValue), \(request.window)"
            case .restoreSize(let request, _, _): request.window.description
            case .work(let name, _): name
            }
        }
    }

    /// A job, with its signpost interval (see "Signposts" above), open from
    /// the moment the job was queued until it's done.
    ///
    /// A job the queue drops because Ruta is quitting never closes its
    /// interval: a recording shows it running to the end.
    private struct QueuedJob: Sendable {
        let job: Job
        let interval: OSSignpostIntervalState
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
        queue.start { [weak self] queued in
            await self?.run(queued)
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
        guard enqueue(.command(command)) else {
            logger.notice("Ignoring \(command.identifier, privacy: .public): commands have stopped")
            return
        }
    }

    /// Queues `request` to run like ``RutaCommand/snap(_:)`` for its action,
    /// but on the window and display it names: see ``WindowSnapRequest``.
    ///
    /// Returns at once. The outcome arrives through ``results()`` as the
    /// result of that snap command, so feedback, Undo Last Layout, Restore
    /// and cycling treat it like a key press: pressing the action's hotkey
    /// next cycles on from the size the drop gave the window. A drop whose
    /// window was resized since its press leaves the window, and the cycle,
    /// be: see "A drop that was a resize" above.
    public func submit(_ request: WindowSnapRequest) {
        guard enqueue(.windowSnap(request)) else {
            logger.notice("Ignoring a drop on a snap zone: commands have stopped")
            return
        }
    }

    /// Queues `request`, to give a window dragged away from where Ruta
    /// placed it its own size back (see ``RestoreSizeRequest``), and calls
    /// `answer` once that's done or declined.
    ///
    /// The request goes in the same queue as commands, so it never
    /// interleaves with a hotkey's reads and moves. Unlike a command, it
    /// publishes no result: the resize is part of the user's drag, so there
    /// is nothing to give feedback about. The caller hears how it went
    /// through `answer` instead.
    ///
    /// ## Queued before it returns
    /// Like ``submit(_:)-(WindowSnapRequest)``, this returns with the
    /// request already in the queue, and the answer comes later, when the
    /// job has run. It isn't `async` on purpose. Drag-to-snap handles the
    /// mouse one event at a time, without suspending, and calling an
    /// `async` function from there takes a `Task`, which starts only later:
    /// by then the release that ends the drag may have been handled, and
    /// its drop queued first. Queuing at once keeps every request ahead of
    /// the drop that ends the same press, which "A drop that was a resize"
    /// above relies on.
    ///
    /// - Parameters:
    ///   - request: The window, and the press that started dragging it.
    ///   - isLatestPress: Whether a press, by number, is still the user's
    ///     latest: no other press has started since. Asked about
    ///     `request`'s press once, just before the window is resized. A
    ///     command running slowly can hold the queue past the end of the
    ///     drag that asked; resized during the user's next drag, around the
    ///     old press's grab point, the window would jump under the pointer,
    ///     and that drag, expecting no resize of Ruta's, would end. So once
    ///     the user has pressed again, the request leaves the size be. It
    ///     still reads the window first: the press's drop may still be
    ///     waiting in the queue, and a window resized since the press,
    ///     during the later press or otherwise, must skip it (see "A drop
    ///     that was a resize" above). A press that has only ended (a quick
    ///     flick, let go before the request ran) is still the latest, and
    ///     its window still gets its size back.
    ///   - answer: Called on the main actor, once the job has run, with
    ///     how it went: never before this returns. Drag-to-snap needs the
    ///     answer to know whose the window's resizes are, and whether the
    ///     press is a drag at all: after Ruta's resize the drag expects
    ///     them; after ``RestoreSizeOutcome/beingResized`` the drag ends;
    ///     after any other decline a resize is the user's and ends it.
    ///     Never called once commands have stopped (see "Lifecycle" above).
    public func restoreSize(
        _ request: RestoreSizeRequest, isLatestPress: @escaping @MainActor @Sendable (Int) -> Bool,
        answer: @escaping @MainActor @Sendable (RestoreSizeOutcome) -> Void
    ) {
        guard enqueue(.restoreSize(request, isLatestPress: isLatestPress, answer: answer)) else {
            logger.notice("Ignoring a window dragged away: commands have stopped")
            return
        }
    }

    /// Queues `work` to run like a command: after every command submitted
    /// before it, before any submitted after it, and never alongside one.
    ///
    /// For work that reads windows and must see them settled, such as the
    /// debug dump: it then describes the windows after the commands before it
    /// have finished moving them.
    ///
    /// - Parameter name: What the work is ("Debug dump"), which its signpost
    ///   opens with, so a recording says what held the queue.
    public func submit(named name: String, _ work: @escaping @MainActor @Sendable () async -> Void) {
        guard enqueue(.work(name: name, work)) else {
            logger.notice("Ignoring queued work: commands have stopped")
            return
        }
    }

    /// A new stream of every command's result from now on.
    public func results() -> AsyncStream<CommandResult> {
        broadcaster.stream()
    }

    /// Queues `job`, opening its signpost interval.
    ///
    /// - Returns: False when the queue has stopped and dropped the job. Its
    ///   interval is closed at once.
    private func enqueue(_ job: Job) -> Bool {
        let name = job.signpostName
        let interval = signposter.beginInterval(
            name, id: signposter.makeSignpostID(), "\(job.signpostDetail, privacy: .public)")
        guard queue.submit(QueuedJob(job: job, interval: interval)) else {
            signposter.endInterval(name, interval, "dropped: commands have stopped")
            return false
        }
        return true
    }

    // MARK: Asking

    /// Whether `window`, at `frame`, gets its own size back if the user
    /// drags it away now: the size of its Restore frame.
    ///
    /// Drag-to-snap asks as a drag begins, with the window's frame at the
    /// press, to decide whether to submit a ``RestoreSizeRequest``. False
    /// when:
    /// - Restoring the size is turned off
    ///   (``SnapAreaOptions/restoresSizeWhenDraggedAway``).
    /// - ``RestoreFrames/sizeToRestore(for:at:)`` finds none: the window
    ///   isn't where Ruta's latest streak of moves left it (Ruta never moved
    ///   it, or someone else has since), its size isn't one Ruta chose by
    ///   placing it (the user made it larger or smaller since, say), or the
    ///   streak didn't change its size, so there is nothing to give back.
    ///
    /// Only whether, not what size: drag-to-snap needs nothing more, and
    /// the request looks the size up again when it runs.
    ///
    /// Answers at once from what the dispatcher remembers, without reading
    /// any window: `frame` is the fresh reading. The request checks the
    /// streak again when it runs, in case a command queued before it moved
    /// the window meanwhile.
    public func shouldRestoreSize(for window: WindowID, at frame: CGRect) -> Bool {
        configuration.config.snap.snapAreas.restoresSizeWhenDraggedAway
            && restoreFrames.sizeToRestore(for: window, at: frame) != nil
    }

    // MARK: Running

    /// Runs a queued job, then closes its signpost interval with how it
    /// went.
    private func run(_ queued: QueuedJob) async {
        let ending = await run(queued.job)
        signposter.endInterval(queued.job.signpostName, queued.interval, "\(ending, privacy: .public)")
    }

    /// Runs `job`, and returns how it went, for its signpost.
    private func run(_ job: Job) async -> String {
        switch job {
        case .command(let command):
            return await run(command).description
        case .windowSnap(let request):
            return await run(request).description
        case .restoreSize(let request, let isLatestPress, let answer):
            let outcome = await run(request, isLatestPress: isLatestPress)
            answer(outcome)
            return "\(outcome)"
        case .work(_, let work):
            await work()
            return "done"
        }
    }

    private func run(_ command: RutaCommand) async -> CommandOutcome {
        cycle.commandStarted(command)
        let outcome: CommandOutcome
        do {
            outcome = try await execute(command)
        } catch {
            outcome = error.outcome
        }
        finish(command, with: outcome)
        return outcome
    }

    /// Runs `request` as the snap command for its action.
    ///
    /// A drop whose press's size request found the window resized since the
    /// press is skipped before anything else, cycling included: see "A drop
    /// that was a resize" above.
    private func run(_ request: WindowSnapRequest) async -> CommandOutcome {
        let command = RutaCommand.snap(request.action)
        if let press = request.press, press == latestPressBeingResized {
            let skipped = CommandOutcome.nothingToDo(.windowBeingResized)
            finish(command, with: skipped)
            return skipped
        }
        cycle.commandStarted(command)
        let outcome: CommandOutcome
        do {
            outcome = try await snap(request, as: command)
        } catch {
            outcome = error.outcome
        }
        finish(command, with: outcome)
        return outcome
    }

    /// Gives the window `request` names its own size back, partway through
    /// the user's drag, keeping the point they grabbed under the pointer
    /// (``DragAwayResize``). Returns how it went:
    /// ``RestoreSizeOutcome/resized``; ``RestoreSizeOutcome/beingResized``
    /// when the window is another size than at the press (below); or
    /// ``RestoreSizeOutcome/declined`` when it declined for any other
    /// reason below, left the size be because the user has pressed again
    /// since (`isLatestPress`: see ``restoreSize(_:isLatestPress:answer:)``),
    /// or the move failed.
    ///
    /// ## Part of the drag, not a command
    /// The user didn't ask Ruta for this; it's how their drag behaves. So it
    /// publishes no result (no feedback, no sound), and it's remembered
    /// nowhere: not in ``UndoHistory``, and not in ``RestoreFrames``, whose
    /// streak stays as it was. That's what keeps Restore right afterwards,
    /// because the drag that follows is the user's own move:
    /// - Dropped on a zone, the snap's ``WindowSnapRequest/frameBeforeDrag``
    ///   is the frame at the press, still where the streak left the window.
    ///   So the streak goes on, and Restore still returns the window to the
    ///   user's own frame.
    /// - Let go anywhere else, the window is no longer where the streak left
    ///   it, so Restore rightly finds nothing to put back.
    ///
    /// ``CycleTracker`` is left alone too. The window is no longer where the
    /// last snap or tile left it, so the next press of that hotkey starts
    /// the cycle over, as after any move by hand.
    ///
    /// ## Checked again
    /// The size was looked up as the drag began
    /// (``shouldRestoreSize(for:at:)``), but a command queued before this
    /// request may have moved or resized the window since. So the streak is
    /// checked again against the frame at the press
    /// (``RestoreFrames/sizeToRestore(for:at:)``), and the window is read
    /// fresh, the way a drop is (``SnapDropRules/window(_:ownedBy:from:)``:
    /// only its app's windows, and never an ignored app's).
    ///
    /// The fresh read must also find the window the size it had at the
    /// press (``FrameMatch/reportsSameSize(_:_:)``, the same question
    /// drag-to-snap asks as the drag begins). A drag by the title bar never
    /// changes the size, so a window that's another size now was resized
    /// since the press. Most often it's being resized by an edge, and an
    /// app that reported the resize late let drag-to-snap take it for a
    /// drag; but whatever resized it since, up to this read, counts (see "A
    /// drop that was a resize" above). Resizing it to its own size would
    /// fight the user's hand, or undo their latest size. The answer,
    /// ``RestoreSizeOutcome/beingResized``, ends the drag in drag-to-snap,
    /// if it's still under way. The press is remembered too, so if the user
    /// let go on a zone first, the drop that asked to snap the window leaves
    /// it be.
    ///
    /// The streak is checked first, so a window a command resized since
    /// the press is declined for that, and not taken for one being resized:
    /// its drop still snaps.
    ///
    /// Last, just before the resize, the request must still belong to the
    /// user's latest press: see ``restoreSize(_:isLatestPress:answer:)``.
    /// It's asked only then, after the read, so a press whose window was
    /// resized since is remembered even when the user has pressed again:
    /// its drop may already be in the queue.
    private func run(
        _ request: RestoreSizeRequest, isLatestPress: @MainActor (Int) -> Bool
    ) async -> RestoreSizeOutcome {
        let id = request.window.description
        guard let size = restoreFrames.sizeToRestore(for: request.window, at: request.frameAtPress) else {
            logger.info("Leaving \(id, privacy: .public) at its size: no longer where Ruta left it, or its own size")
            return .declined
        }
        let window: WindowSnapshot
        do {
            window = try await SnapDropRules(config: configuration.config)
                .window(request.window, ownedBy: request.owner, from: windows)
        } catch {
            logger.info("Leaving \(id, privacy: .public) at its size: \(String(describing: error), privacy: .public)")
            return .declined
        }
        guard FrameMatch.reportsSameSize(request.frameAtPress.size, window.frame.size) else {
            logger.info("Leaving \(id, privacy: .public) at its size: it was resized since the press")
            latestPressBeingResized = request.press
            return .beingResized
        }
        guard !FrameMatch.matches(window.frame.size, size) else {
            logger.debug("Leaving \(id, privacy: .public) at its size: it already has its own")
            return .declined
        }

        // Asked last, and right before the resize: the user may have pressed
        // again while the request waited its turn, or while the window was
        // read.
        guard isLatestPress(request.press) else {
            logger.info("Leaving \(id, privacy: .public) at its size: the user has pressed again since")
            return .declined
        }

        let frame = DragAwayResize.frame(resizing: window.frame, to: size, grabbedAt: request.grabOffset)
        // Straight to the mover: apply(_:to:sizing:recordingUndo:) would
        // record the move for Undo and Restore, which this must not be (see
        // above).
        let report = await mover.apply(LayoutPlan([Placement(windowID: window.id, frame: frame)]))
        switch report.outcomes[window.id] {
        case .placed(let actualFrame):
            logger.info(
                """
                Gave \(id, privacy: .public) its own size back as it was dragged away: \
                \(actualFrame.width, privacy: .public)×\(actualFrame.height, privacy: .public)
                """)
            return .resized
        case .failed(let failure):
            logger.notice(
                "Couldn't give \(id, privacy: .public) its own size back: \(String(describing: failure), privacy: .public)"
            )
            return .declined
        case nil:
            logger.notice("Couldn't give \(id, privacy: .public) its own size back: the move reported nothing")
            return .declined
        }
    }

    /// Logs and publishes how `command` went.
    private func finish(_ command: RutaCommand, with outcome: CommandOutcome) {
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
        let report = await apply(plan, to: [window], sizing: MoveSizing(action))
        cycle.record(
            command, variant: variant, of: variantCount, leavingWindowsAt: Self.frames(of: [window], after: report))
        return .applied(AppliedLayout(plan: plan, report: report, variant: variant))
    }

    /// Snaps the window `request` names on the display it names: a window
    /// dropped on a snap zone.
    ///
    /// Which windows a drop may snap, and the frame one gets, are
    /// ``SnapDropRules``, the same rules drag-to-snap's preview follows, so
    /// the window lands where the preview showed. That's always the first
    /// size (½ for a half): dropping a window again is a new placement, not
    /// a repeat press. The press is recorded for cycling all the same, so the
    /// action's hotkey pressed next goes on to ⅔.
    ///
    /// A drop whose window was resized since its press never gets here:
    /// ``run(_:)-(WindowSnapRequest)`` skips it first.
    private func snap(
        _ request: WindowSnapRequest, as command: RutaCommand
    ) async throws(CommandStop)
        -> CommandOutcome
    {
        // One config for the whole drop: the window it may snap, and the
        // frame it plans.
        let rules = SnapDropRules(config: configuration.config)
        let window: WindowSnapshot
        do {
            window = try await rules.window(request.window, ownedBy: request.owner, from: windows)
        } catch {
            throw CommandStop(error)
        }
        let layout = await screens.currentLayout()
        // The display was there a moment ago, when the window was dropped on
        // it. If it has just been unplugged, there's nowhere to snap to.
        guard let display = layout.displays.first(where: { $0.id == request.display }) else {
            throw .nothingToDo(.actionNotApplicable(request.action))
        }
        guard let target = rules.frame(for: request.action, window: window.frame, on: display) else {
            throw .nothingToDo(.actionNotApplicable(request.action))
        }

        let plan = LayoutPlan([Placement(windowID: window.id, frame: target)])
        // Undo and Restore remember the window where it was before the drag,
        // not where it was dropped: see WindowSnapRequest.frameBeforeDrag.
        let before = request.frameBeforeDrag.map { window.withFrame($0) } ?? window
        let report = await apply(plan, to: [before], sizing: MoveSizing(request.action))
        cycle.record(
            command, variant: SnapDropRules.variant, of: rules.planner.variantCount(for: request.action),
            leavingWindowsAt: Self.frames(of: [window], after: report))
        return .applied(AppliedLayout(plan: plan, report: report, variant: SnapDropRules.variant))
    }

    /// Puts the focused window back where it was before Ruta's latest
    /// streak of moves, and ends the streak.
    private func restore() async throws(CommandStop) -> CommandOutcome {
        let window = try await focusedWindow()
        guard let frame = restoreFrames.restoreFrame(for: window.id, at: window.frame) else {
            throw .nothingToDo(.noRestoreFrame)
        }
        let plan = LayoutPlan([Placement(windowID: window.id, frame: frame)])
        // The user's own frame, so their own size. (A restore that happened
        // ends the streak just below, so the mark is never asked about.)
        let report = await apply(plan, to: [window], sizing: .chosenByUser)
        // Only a restore that happened ends the streak. A window that didn't
        // move (its app was busy, say) is still where Ruta left it, and the
        // next Restore must still know where to send it.
        if report.actualFrames[window.id] != nil {
            restoreFrames.endStreak(for: window.id)
        }
        return .applied(AppliedLayout(plan: plan, report: report))
    }

    /// Tiles the scope's windows into a smart grid; a repeat press cycles
    /// through the best grid shapes.
    private func tile(_ scope: TileScope, as command: RutaCommand) async throws(CommandStop) -> CommandOutcome {
        // One config for the whole command: the scope it reads and resolves,
        // and the grid it plans.
        let config = configuration.config
        let resolver = ScopeResolver(config: config)
        let context = try await readContext(for: scope, resolver: resolver)
        let target: TileTarget
        do {
            target = try resolver.resolve(scope, in: context, marked: marks.ids)
        } catch {
            throw .nothingToDo(error)
        }

        let planner = GridPlanner(options: config.grid, innerGap: config.gaps.inner)
        let variant = cycle.variant(for: command, windowsAt: Self.frames(of: target.windows))
        // The display's orientation, as snapping uses: a side Dock mustn't swap the grid's limits.
        let tile = planner.plan(
            windows: target.windows, in: target.area, orientation: DisplayOrientation(of: target.display),
            variant: variant, appOrder: target.appOrder)

        let report = await apply(tile.layout, to: target.windows, sizing: .chosenByRuta)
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

    /// Puts back the newest remembered layout that still has windows where
    /// Ruta left them, and forgets it.
    ///
    /// Only windows still exactly where the layout left them go back
    /// (``UndoHistory/readiness(of:given:)``); the others stay where they are
    /// now. Layouts passed over on the way back are handled by why they
    /// can't be undone:
    /// - Every window moved since, or closed along with its app: the layout
    ///   can never be undone, so it's forgotten.
    /// - Some windows can't be read right now (minimized, on another Space,
    ///   in an app that isn't responding, or closed while the app runs on):
    ///   the layout is kept, so undo works once the windows are back, but it
    ///   doesn't block the layouts before it.
    ///
    /// Undo isn't itself remembered, so pressing it again steps further back.
    /// If Accessibility access is missing, every layout is kept for later.
    private func undo() async throws(CommandStop) -> CommandOutcome {
        guard !history.layouts.isEmpty else { throw .nothingToDo(.nothingToUndo) }
        var reader = UndoReader(windows: windows)
        var isKeepingLayouts = false
        // The indices are taken once, newest first. Removing the layout at
        // the current index only shifts the newer ones, which come earlier in
        // this walk and have already been visited.
        for index in history.layouts.indices.reversed() {
            let layout = history.layouts[index]
            let frames = try await reader.frames(ownedBy: Set(layout.map(\.owner)))
            switch UndoHistory.readiness(of: layout, given: frames) {
            case .ready(let moves):
                history.remove(at: index)
                let plan = LayoutPlan(moves.map { Placement(windowID: $0.window, frame: $0.before) })
                // Undo can't tell whether the size it puts back was Ruta's
                // or the user's, so it counts as the user's: see
                // MoveSizing.unknown.
                let report = await apply(
                    plan, to: reader.snapshots(of: moves), sizing: .unknown, recordingUndo: false)
                return .applied(AppliedLayout(plan: plan, report: report))
            case .unreadable(let owners):
                if await reader.isAnyRunning(owners) {
                    isKeepingLayouts = true
                } else {
                    history.remove(at: index)
                }
            case .outdated:
                history.remove(at: index)
            }
        }
        throw .nothingToDo(isKeepingLayouts ? .windowsUnavailable : .windowsMovedOrClosed)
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
        try rejectIfIgnored(focused)
        logger.debug("Focused window \(focused.id.description, privacy: .public): \(focused.title, privacy: .private)")
        return focused
    }

    /// Stops the command if `window`'s app is one the user told Ruta to
    /// leave alone.
    private func rejectIfIgnored(_ window: WindowSnapshot) throws(CommandStop) {
        if let bundleID = window.app.bundleID, configuration.config.ignoredBundleIDs.contains(bundleID) {
            throw .nothingToDo(.ignoredApp(bundleID))
        }
    }

    /// Everything ``ScopeResolver`` needs for `scope`, read fresh.
    ///
    /// Only the windows of the apps the scope can include are read (see
    /// ``owners(of:frontmost:resolver:)``). If the frontmost app refuses
    /// Ruta's requests, the refusal is the outcome when the command is about
    /// that app; for the other scopes its focused window is simply unknown.
    private func readContext(
        for scope: TileScope, resolver: ScopeResolver
    ) async throws(CommandStop)
        -> WindowContext
    {
        let frontmost = await windows.frontmostApplication()
        let focused: WindowSnapshot?
        do {
            focused = try await windows.focusedWindow()
        } catch .accessDenied where scope != .frontmostApp {
            focused = nil
        } catch {
            throw CommandStop(error)
        }

        let owners = await owners(of: scope, frontmost: frontmost, resolver: resolver)
        let eligible: [WindowSnapshot]
        do {
            eligible = try await windows.eligibleWindows(ownedBy: owners)
        } catch {
            throw CommandStop(error)
        }
        let layout = await screens.currentLayout()
        return WindowContext(frontmostApp: frontmost, focusedWindow: focused, eligibleWindows: eligible, layout: layout)
    }

    /// The processes whose windows `scope` can include, or nil when any app's
    /// can.
    ///
    /// Reading windows asks each app over Accessibility, one after another,
    /// and an app that's busy can take the whole messaging timeout to answer.
    /// So a scope that names its apps reads only those: the frontmost app's
    /// windows, or the running copies of a group's or the picked apps.
    /// Marks hold only window IDs, so tiling them reads every app.
    private func owners(
        of scope: TileScope, frontmost: RunningApplication?, resolver: ScopeResolver
    ) async
        -> Set<ProcessID>?
    {
        switch scope {
        case .frontmostApp:
            return Set(frontmost.map { [$0.pid] } ?? [])
        case .group, .apps:
            let bundleIDs = Set(resolver.namedApps(of: scope) ?? [])
            let running = await windows.runningApplications()
            return Set(running.filter { $0.bundleID.map(bundleIDs.contains) ?? false }.map(\.pid))
        case .allVisible, .marked:
            return nil
        }
    }

    // MARK: Applying

    /// Applies `plan` to `windows` (as they were just read) and remembers the
    /// moves for restore and, unless `recordingUndo` is false, for undo.
    ///
    /// - Parameter sizing: Who chose the size the moves leave the windows at,
    ///   which ``RestoreFrames`` keeps so that only a window at a size Ruta
    ///   chose gets its own size back when it's dragged away.
    private func apply(
        _ plan: LayoutPlan, to windows: [WindowSnapshot], sizing: MoveSizing, recordingUndo: Bool = true
    ) async
        -> ApplyReport
    {
        let report = await mover.apply(plan)
        let moves = WindowMove.moves(of: windows, in: report)
        if recordingUndo {
            history.record(moves)
        }
        restoreFrames.record(moves, sizing: sizing)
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

    /// The stop a drop the rules refuse means.
    init(_ refusal: SnapDropRefusal) {
        switch refusal {
        case .unreadable(let error): self.init(error)
        case .windowGone: self = .nothingToDo(.windowGone)
        case .ignoredApp(let bundleID): self = .nothingToDo(.ignoredApp(bundleID))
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

/// Reads what undo needs as it walks back through the history, and no more.
///
/// Each layout's apps are read when undo reaches that layout, and each app
/// only once per press: most presses stop at the newest layout, so most read
/// just its apps. The running apps are read only if a layout's windows
/// couldn't be found, to tell whether they may still come back.
private struct UndoReader {
    private let windows: any WindowProviding
    /// Every window read so far this press, by ID.
    private var snapshots: [WindowID: WindowSnapshot] = [:]
    /// The apps whose windows have been read.
    private var readOwners: Set<ProcessID> = []
    /// The running apps' processes, once read.
    private var running: Set<ProcessID>?

    init(windows: any WindowProviding) {
        self.windows = windows
    }

    /// The frame of every eligible window read so far, after reading the
    /// windows of whichever of `owners` haven't been read yet.
    mutating func frames(ownedBy owners: Set<ProcessID>) async throws(CommandStop) -> [WindowID: CGRect] {
        let unread = owners.subtracting(readOwners)
        if !unread.isEmpty {
            let read: [WindowSnapshot]
            do {
                read = try await windows.eligibleWindows(ownedBy: unread)
            } catch {
                throw CommandStop(error)
            }
            for window in read where snapshots[window.id] == nil {
                snapshots[window.id] = window
            }
            readOwners.formUnion(unread)
        }
        return snapshots.mapValues(\.frame)
    }

    /// The windows of `moves`, as last read.
    func snapshots(of moves: [WindowMove]) -> [WindowSnapshot] {
        moves.compactMap { snapshots[$0.window] }
    }

    /// Whether any of `owners` is still running.
    mutating func isAnyRunning(_ owners: Set<ProcessID>) async -> Bool {
        let running: Set<ProcessID>
        if let known = self.running {
            running = known
        } else {
            running = Set(await windows.runningApplications().map(\.pid))
            self.running = running
        }
        return !running.isDisjoint(with: owners)
    }
}
