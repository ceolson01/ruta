import CoreGraphics
import Observation
import RutaCore
import Synchronization
import Testing

@testable import RutaFeatures

/// The snaps drag-to-snap asked for, observable so a test can wait for one.
@Observable
final class DropRecorder {
    private(set) var requests: [WindowSnapRequest] = []

    func record(_ request: WindowSnapRequest) {
        requests.append(request)
    }
}

/// The windows drag-to-snap asked to give their own size back, the
/// questions it asked first, and the answers it got, observable so a test
/// can wait for them.
@Observable
final class RestoreRecorder {
    private(set) var requests: [RestoreSizeRequest] = []
    /// Each window and frame drag-to-snap asked about.
    private(set) var questions: [(window: WindowID, frame: CGRect)] = []
    /// How each request went, in the order the answers came back.
    private(set) var answers: [RestoreSizeOutcome] = []

    func record(_ request: RestoreSizeRequest) {
        requests.append(request)
    }

    func recordAnswer(_ outcome: RestoreSizeOutcome) {
        answers.append(outcome)
    }

    func recordQuestion(_ window: WindowID, at frame: CGRect) {
        questions.append((window, frame))
    }
}

/// A started ``DragToSnap`` wired to fakes.
final class DragToSnapHarness {
    let desktop: FakeDesktop
    let mouse = FakeMouse()
    let hits: FakeWindowHits
    let events = FakeEventSource()
    let permissions: FakePermissions
    let accessibility: AccessibilityStatus
    let configuration: ConfigController
    let drops = DropRecorder()
    let restores = RestoreRecorder()
    /// Carries out each drop and size restore on ``desktop``, and says
    /// whether a window has a size to get back, as in the app; nil unless
    /// asked for, so most tests only see the requests, and every size
    /// restore is answered as if it resized the window.
    let dispatcher: CommandDispatcher?
    let dragToSnap: DragToSnap

    /// Drag-to-snap on `desktop`, where every press lands on `pressed`.
    ///
    /// - Parameters:
    ///   - windows: Reads the dragged window; `desktop` itself unless a test
    ///     needs to hold the read.
    ///   - snapsDrops: Whether a dispatcher on the same desktop and config
    ///     snaps each dropped window, and answers and carries out size
    ///     restores, as the app's does.
    ///   - restoresSize: The answer drag-to-snap gets when it asks whether
    ///     a window has a size to get back, when there's no dispatcher to
    ///     ask.
    init(
        _ desktop: FakeDesktop, pressing pressed: WindowHit?, access: AccessibilityAccess = .allApps,
        config: RutaConfig = .default, windows: (any WindowProviding)? = nil, snapsDrops: Bool = false,
        restoresSize: Bool = false
    ) async {
        self.desktop = desktop
        hits = FakeWindowHits(window: pressed)
        permissions = FakePermissions(access: access)
        accessibility = AccessibilityStatus(permissions: permissions)
        configuration = ConfigController(store: FakeConfigStore(stored: config))
        let dispatcher =
            snapsDrops
            ? CommandDispatcher(
                windows: desktop, mover: desktop, screens: desktop, configuration: configuration,
                marks: MarkedWindows(events: events))
            : nil
        self.dispatcher = dispatcher
        let drops = drops
        let restores = restores
        dragToSnap = DragToSnap(
            mouse: mouse, windowsUnderPointer: hits, windows: windows ?? desktop, screens: desktop, events: events,
            accessibility: accessibility, configuration: configuration,
            perform: { request in
                drops.record(request)
                dispatcher?.submit(request)
            },
            restoreSize: { request, isLatestPress, answer in
                restores.record(request)
                let reply: @MainActor @Sendable (RestoreSizeOutcome) -> Void = { outcome in
                    // Recorded just before drag-to-snap hears the answer,
                    // with nothing in between: a test that waits for it
                    // sees the answer handled.
                    restores.recordAnswer(outcome)
                    answer(outcome)
                }
                guard let dispatcher else {
                    // Answered as if Ruta resized the window, once this has
                    // returned, as the dispatcher's queue answers.
                    Task { reply(.resized) }
                    return
                }
                dispatcher.restoreSize(request, isLatestPress: isLatestPress, answer: reply)
            },
            shouldRestoreSize: { window, frame in
                restores.recordQuestion(window, at: frame)
                return dispatcher.map { $0.shouldRestoreSize(for: window, at: frame) } ?? restoresSize
            })
        await configuration.start()
        accessibility.start()
        dispatcher?.start()
        dragToSnap.start()
    }

    /// Presses on the window and starts dragging it, and waits until
    /// drag-to-snap has read it and follows the drag.
    ///
    /// The pointer's move and the window's come through different streams,
    /// the mouse's and Accessibility's, and nothing orders one stream's
    /// events against the other's. So the move to 10 points from the press
    /// may be handled before the read is back or after, even after this
    /// returns. Mouse events sent next are handled after it, in order, but
    /// a window event sent next may not be. A test that sends one, and
    /// needs the pointer handled first, waits for what that move causes,
    /// such as the request for the window's own size.
    func startDragging(at point: CGPoint) async {
        mouse.send(.pressed(point))
        await waitUntil { [dragToSnap] in dragToSnap.phase == .pressed }
        mouse.send(.dragged(point.applying(.init(translationX: 10, y: 0))))
        if let window = hits.window {
            events.send(.windowMoved(window.id))
        }
        await waitUntil { [dragToSnap] in dragToSnap.phase == .dragging }
    }

    /// Counts the size requests drag-to-snap has made once it's done with
    /// the event that next changes its ``DragToSnap/phase``, before
    /// anything that event set off has run.
    ///
    /// Drag-to-snap must queue a request before it moves on from the event
    /// that asked for it (``DragToSnap/SizeRestorer``), so the release that
    /// comes next always queues its drop behind it. The queue alone can't
    /// show that it did: a request made from a task of its own usually gets
    /// there first anyway, since the mouse stream hands over each event in
    /// a job of its own. So this counts at the one moment that tells:
    /// right after the job that asked, before any task it started.
    ///
    /// How: Observation calls `onChange` while drag-to-snap is still
    /// handling the event, as it publishes the new phase, which it does
    /// before it carries out what the tracker asked for. A task for the
    /// main actor joins the main actor's queue the moment it's made, and
    /// tasks of the same priority run in the order they joined. So the task
    /// made there runs right after the job, ahead of any task drag-to-snap
    /// makes later in it, and counts only what drag-to-snap did without one.
    func countSizeRequestsAfterNextPhaseChange() -> SizeRequestCount {
        let count = SizeRequestCount()
        withObservationTracking {
            _ = dragToSnap.phase
        } onChange: { [restores] in
            Task { @MainActor in count.record(restores.requests.count) }
        }
        return count
    }
}

/// How many size requests drag-to-snap had made at one moment
/// (``DragToSnapHarness/countSizeRequestsAfterNextPhaseChange()``),
/// observable so a test can wait for it.
@Observable
final class SizeRequestCount {
    /// The count; nil until it's taken.
    private(set) var value: Int?

    func record(_ value: Int) {
        self.value = value
    }
}

/// Holds the dispatcher's queue until the test opens it: a slow command
/// running ahead of whatever drag-to-snap asks for.
final class QueueGate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// Returns once the gate is open.
    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    /// Lets everything waiting through, and everything after.
    func open() {
        isOpen = true
        waiting.forEach { $0.resume() }
        waiting = []
    }
}

/// A ``WindowProviding`` whose window reads wait until the test lets them
/// go: a slow Accessibility read, so a release can come before it's back.
nonisolated final class HeldWindowReads: WindowProviding {
    private let desktop: FakeDesktop
    private let held = Mutex(Held())
    private let readStarts = AsyncBroadcaster<Void>()

    private struct Held {
        var isHolding = true
        var reads: [CheckedContinuation<Void, Never>] = []
    }

    /// Reads from `desktop`, each one held until ``letReadsGo()``.
    init(_ desktop: FakeDesktop) {
        self.desktop = desktop
    }

    /// A stream that yields each time a read of eligible windows starts.
    func readStartEvents() -> AsyncStream<Void> {
        readStarts.stream()
    }

    /// Lets every held read finish, and stops holding new ones.
    func letReadsGo() {
        let reads = held.withLock { held in
            held.isHolding = false
            defer { held.reads = [] }
            return held.reads
        }
        for read in reads {
            read.resume()
        }
    }

    func eligibleWindows(ownedBy pids: Set<ProcessID>?) async throws(WindowQueryError) -> [WindowSnapshot] {
        readStarts.yield(())
        await withCheckedContinuation { continuation in
            let isHolding = held.withLock { held in
                if held.isHolding { held.reads.append(continuation) }
                return held.isHolding
            }
            if !isHolding { continuation.resume() }
        }
        return try await desktop.eligibleWindows(ownedBy: pids)
    }

    func frontmostApplication() async -> RunningApplication? {
        await desktop.frontmostApplication()
    }

    func focusedWindow() async throws(WindowQueryError) -> WindowSnapshot? {
        try await desktop.focusedWindow()
    }

    func runningApplications() async -> [RunningApplication] {
        await desktop.runningApplications()
    }
}

@Suite("Drag to snap", .timeLimit(.minutes(1)))
struct DragToSnapTests {
    typealias F = Fixtures

    static let windowFrame = F.cascadeFrame(1, on: F.mainDisplay)
    static let pressed = WindowHit(id: WindowID(rawValue: 1), owner: F.terminal.pid, frame: windowFrame)
    static let titleBar = CGPoint(x: windowFrame.midX, y: windowFrame.minY + 10)
    static let leftEdge = CGPoint(x: 0, y: 540)
    static let middle = CGPoint(x: 960, y: 540)

    func harness(
        access: AccessibilityAccess = .allApps, config: RutaConfig = .default, restoresSize: Bool = false
    ) async -> DragToSnapHarness {
        let harness = await DragToSnapHarness(
            FakeDesktop(windows: F.cascade(1)), pressing: Self.pressed, access: access, config: config,
            restoresSize: restoresSize)
        if access.isGranted && config.snap.snapAreas.isEnabled {
            await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.isWatching }
        }
        return harness
    }

    // MARK: Watching

    @Test("It watches the mouse while Snap Areas is on and Ruta has access")
    func watches() async {
        let harness = await harness()
        #expect(harness.mouse.listenerCount == 1)
    }

    @Test("Without access it doesn't watch, and starts once access is granted")
    func waitsForAccess() async {
        let harness = await harness(access: .none)
        #expect(!harness.dragToSnap.isWatching)
        harness.permissions.change(to: .someApps)
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.isWatching }
        #expect(harness.mouse.listenerCount == 1)
    }

    @Test("Turning Snap Areas off stops the watching at once")
    func turnedOff() async {
        let harness = await harness()
        harness.configuration.update { $0.snap.snapAreas.isEnabled = false }
        await waitUntil { [dragToSnap = harness.dragToSnap] in !dragToSnap.isWatching }
        await waitUntil { [mouse = harness.mouse] in mouse.listenerCount == 0 }
    }

    @Test("Losing access stops the watching")
    func accessRevoked() async {
        let harness = await harness()
        harness.permissions.change(to: .none)
        await waitUntil { [mouse = harness.mouse] in mouse.listenerCount == 0 }
        #expect(!harness.dragToSnap.isWatching)
    }

    @Test("Stopping stops the watching")
    func stops() async {
        let harness = await harness()
        harness.dragToSnap.stop()
        #expect(!harness.dragToSnap.isWatching)
        await waitUntil { [mouse = harness.mouse] in mouse.listenerCount == 0 }
    }

    // MARK: Dragging and dropping

    @Test("Dragging to an edge previews the frame, and dropping there snaps the window")
    func dragAndDrop() async throws {
        let harness = await harness()
        await harness.startDragging(at: Self.titleBar)
        #expect(harness.hits.points == [Self.titleBar])

        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        let planner = SnapPlanner(gaps: GapOptions(), options: SnapOptions())
        let expected = try #require(
            planner.frame(for: .leftHalf, variant: 0, window: Self.windowFrame, on: F.mainDisplay))
        #expect(
            harness.dragToSnap.preview
                == SnapPreview(frame: expected, display: F.mainDisplay, zone: .leftEdge, window: Self.pressed.id))

        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [drops = harness.drops] in !drops.requests.isEmpty }
        #expect(
            harness.drops.requests == [
                WindowSnapRequest(
                    window: Self.pressed.id, owner: F.terminal.pid, action: .leftHalf, display: F.mainDisplay.id,
                    frameBeforeDrag: Self.windowFrame, press: 1)
            ])
        #expect(harness.dragToSnap.preview == nil)
        #expect(harness.dragToSnap.phase == .dropped)
    }

    @Test("The preview uses the configured gaps")
    func previewUsesGaps() async throws {
        let gaps = GapOptions(inner: 20, screenEdge: EdgeInsets(all: 30))
        let harness = await harness(config: RutaConfig(gaps: gaps))
        await harness.startDragging(at: Self.titleBar)
        harness.mouse.send(.dragged(CGPoint(x: 960, y: 0)))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        #expect(harness.dragToSnap.preview?.frame == F.mainDisplay.usableFrame(gaps: gaps))
        #expect(harness.dragToSnap.preview?.zone == .topEdge)
    }

    @Test("Gaps changed mid-drag show from the next zone the pointer enters")
    func gapsChangeMidDrag() async {
        let harness = await harness()
        await harness.startDragging(at: Self.titleBar)
        harness.mouse.send(.dragged(CGPoint(x: 960, y: 0)))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        #expect(harness.dragToSnap.preview?.frame == F.mainDisplay.usableFrame(gaps: GapOptions()))

        let gaps = GapOptions(inner: 20, screenEdge: EdgeInsets(all: 30))
        harness.configuration.update { $0.gaps = gaps }
        harness.mouse.send(.dragged(Self.middle))
        harness.mouse.send(.dragged(CGPoint(x: 960, y: 0)))
        await waitUntil { [dragToSnap = harness.dragToSnap] in
            dragToSnap.preview?.frame == F.mainDisplay.usableFrame(gaps: gaps)
        }
    }

    @Test("Leaving the zone hides the preview, and releasing there snaps nothing")
    func dropOutside() async {
        let harness = await harness()
        await harness.startDragging(at: Self.titleBar)
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        harness.mouse.send(.dragged(Self.middle))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview == nil }
        harness.mouse.send(.released(Self.middle))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }
        #expect(harness.drops.requests.isEmpty)
    }

    @Test("A window flicked into a zone and let go before it's been read still snaps there")
    func flick() async {
        let desktop = FakeDesktop(windows: F.cascade(1))
        let slowReads = HeldWindowReads(desktop)
        let harness = await DragToSnapHarness(desktop, pressing: Self.pressed, windows: slowReads)
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.isWatching }
        let readStarts = slowReads.readStartEvents()

        harness.mouse.send(.pressed(Self.titleBar))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        harness.events.send(.windowMoved(Self.pressed.id))
        for await _ in readStarts { break }

        // Let go in a zone while the read is still under way.
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .releasedDuringRead }
        #expect(harness.drops.requests.isEmpty)

        slowReads.letReadsGo()
        await waitUntil { [drops = harness.drops] in !drops.requests.isEmpty }
        #expect(
            harness.drops.requests == [
                WindowSnapRequest(
                    window: Self.pressed.id, owner: F.terminal.pid, action: .leftHalf, display: F.mainDisplay.id,
                    frameBeforeDrag: Self.windowFrame, press: 1)
            ])
        #expect(harness.dragToSnap.phase == .dropped)
    }

    @Test("A plain click snaps nothing, even at an edge")
    func plainClick() async {
        let harness = await harness()
        harness.mouse.send(.pressed(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }
        #expect(harness.drops.requests.isEmpty)
    }

    @Test("Turning Snap Areas off mid-drag hides the preview and forgets the drag")
    func turnedOffMidDrag() async {
        let harness = await harness()
        await harness.startDragging(at: Self.titleBar)
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }

        harness.configuration.update { $0.snap.snapAreas.isEnabled = false }
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview == nil }
        #expect(harness.dragToSnap.phase == .idle)
        // Nothing hears the mouse while Snap Areas is off.
        await waitUntil { [mouse = harness.mouse] in mouse.listenerCount == 0 }

        // Back on before the button comes up: the release finds no drag to
        // drop, because the drag was forgotten, not paused.
        harness.configuration.update { $0.snap.snapAreas.isEnabled = true }
        await waitUntil { [mouse = harness.mouse] in mouse.listenerCount == 1 }
        harness.mouse.send(.released(Self.leftEdge))
        // Mouse events are handled in order, so once this press is, the
        // release before it has been too.
        harness.mouse.send(.pressed(Self.middle))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        #expect(harness.drops.requests.isEmpty)
    }

    @Test("A zone turned off mid-drag still snaps until the drag ends; the next drag goes by the new zones")
    func zoneChangesApplyFromNextDrag() async {
        let harness = await harness()
        await harness.startDragging(at: Self.titleBar)
        harness.configuration.update { $0.snap.snapAreas.enabledZones.remove(.leftEdge) }
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview?.zone == .leftEdge }
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [drops = harness.drops] in drops.requests.count == 1 }

        await harness.startDragging(at: Self.titleBar)
        harness.mouse.send(.dragged(Self.leftEdge))
        harness.mouse.send(.released(Self.leftEdge))
        // Released outside every zone that's on: the press ends with no drop.
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }
        #expect(harness.drops.requests.count == 1)
    }

    // MARK: Dragged away

    /// What drag-to-snap asks for when the pressed window is dragged away.
    static let restoreRequest = RestoreSizeRequest(
        press: 1, window: pressed.id, owner: F.terminal.pid, frameAtPress: windowFrame, pressPoint: titleBar)

    @Test("As a drag begins it asks whether the window has a size to get back, about its frame at the press")
    func asksAtDragStart() async {
        let harness = await harness()
        await harness.startDragging(at: Self.titleBar)
        #expect(harness.restores.questions.map(\.window) == [Self.pressed.id])
        #expect(harness.restores.questions.map(\.frame) == [Self.windowFrame])
        // Nothing to get back, so nothing asked for.
        #expect(harness.restores.requests.isEmpty)
    }

    @Test("A window with a size to get back asks for it as the drag begins, from the press")
    func restoresAtDragStart() async {
        let harness = await harness(restoresSize: true)
        await harness.startDragging(at: Self.titleBar)
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        #expect(harness.restores.requests == [Self.restoreRequest])
    }

    @Test("A click that jitters a snapped window keeps its size: it was never dragged far enough")
    func clickJitterKeepsSize() async {
        let harness = await harness(restoresSize: true)
        harness.mouse.send(.pressed(Self.titleBar))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        let jittered = Self.titleBar.applying(.init(translationX: 2, y: 1))
        harness.mouse.send(.dragged(jittered))
        harness.events.send(.windowMoved(Self.pressed.id))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .dragging }
        harness.mouse.send(.released(jittered))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }
        #expect(harness.restores.requests.isEmpty)
    }

    @Test("A window getting its size back previews the zone's frame, as any other does")
    func previewWhileRestoring() async throws {
        let harness = await harness(restoresSize: true)
        await harness.startDragging(at: Self.titleBar)
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        let planner = SnapPlanner(gaps: GapOptions(), options: SnapOptions())
        let expected = try #require(
            planner.frame(for: .leftHalf, variant: 0, window: Self.windowFrame, on: F.mainDisplay))
        #expect(
            harness.dragToSnap.preview
                == SnapPreview(frame: expected, display: F.mainDisplay, zone: .leftEdge, window: Self.pressed.id))
    }

    @Test("Ruta's own resize doesn't end the drag: the window still drops on a zone")
    func dragSurvivesRestore() async {
        let harness = await harness(restoresSize: true)
        await harness.startDragging(at: Self.titleBar)
        // Asked for once the pointer is far enough. Waited for, because the
        // resize below comes through Accessibility's stream, not the
        // mouse's, and could otherwise be handled before the move that
        // asks, while a resize still counts as the user's and ends the drag.
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        // Ruta's resize is reported. The two streams aren't ordered against
        // each other, so it may be handled before the pointer reaches the
        // edge or after; either way the drag must carry on and drop. The
        // tracker's tests check each case on its own.
        harness.events.send(.windowResized(Self.pressed.id))
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [drops = harness.drops] in !drops.requests.isEmpty }
        #expect(harness.drops.requests.map(\.action) == [.leftHalf])
    }

    @Test("Minimizing or closing the window still ends the drag, though it's getting its size back")
    func minimizeEndsDrag() async {
        for event in [SystemEvent.windowMinimized(Self.pressed.id), .windowDestroyed(Self.pressed.id)] {
            let harness = await harness(restoresSize: true)
            await harness.startDragging(at: Self.titleBar)
            harness.events.send(event)
            await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        }
    }

    @Test("Without a size to get back, a resize still ends the drag")
    func resizeEndsDragWithoutRestore() async {
        let harness = await harness()
        await harness.startDragging(at: Self.titleBar)
        harness.events.send(.windowResized(Self.pressed.id))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }
        #expect(harness.drops.requests.isEmpty)
    }

    @Test("A window flicked away and let go outside every zone before it's been read gets its size back")
    func flickAwayRestores() async {
        let desktop = FakeDesktop(windows: F.cascade(1))
        let slowReads = HeldWindowReads(desktop)
        let harness = await DragToSnapHarness(
            desktop, pressing: Self.pressed, windows: slowReads, restoresSize: true)
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.isWatching }
        let readStarts = slowReads.readStartEvents()

        harness.mouse.send(.pressed(Self.titleBar))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        harness.events.send(.windowMoved(Self.pressed.id))
        for await _ in readStarts { break }
        harness.mouse.send(.released(Self.middle))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .releasedDuringRead }

        slowReads.letReadsGo()
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        #expect(harness.restores.requests == [Self.restoreRequest])
        #expect(harness.drops.requests.isEmpty)
        #expect(harness.dragToSnap.phase == .idle)
    }

    @Test("Snapped, dragged away and dropped on a zone: its size comes back, and Restore still knows the way home")
    func dragAwayEndToEnd() async throws {
        let harness = await DragToSnapHarness(FakeDesktop(windows: F.cascade(1)), pressing: nil, snapsDrops: true)
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.isWatching }
        let dispatcher = try #require(harness.dispatcher)
        var results = dispatcher.results().makeAsyncIterator()

        // A hotkey snaps the window to the right half.
        dispatcher.submit(.snap(.rightHalf))
        _ = await results.next(isolation: #isolation)
        let snapped = try #require(harness.desktop.frame(of: 1))
        harness.hits.window = WindowHit(id: Self.pressed.id, owner: F.terminal.pid, frame: snapped)

        // The user drags it away by its title bar: it gets its own size back.
        await harness.startDragging(at: CGPoint(x: snapped.midX, y: snapped.minY + 10))
        await waitUntil { [restores = harness.restores] in restores.answers == [.resized] }
        #expect(harness.desktop.frame(of: 1)?.size == Self.windowFrame.size)
        // Accessibility reports Ruta's resize after the answer; the drag
        // carries on.
        harness.events.send(.windowResized(Self.pressed.id))

        // Dropped on the left edge: snapped there.
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        let preview = try #require(harness.dragToSnap.preview)
        harness.mouse.send(.released(Self.leftEdge))
        #expect(await results.next(isolation: #isolation)?.command == .snap(.leftHalf))
        #expect(harness.desktop.frame(of: 1) == preview.frame)

        // Restore goes back to where the user had it before the first snap.
        dispatcher.submit(.restore)
        _ = await results.next(isolation: #isolation)
        #expect(harness.desktop.frame(of: 1) == Self.windowFrame)
    }

    /// A harness with one window, which its dispatcher has snapped with
    /// `action` (the right half unless a test says otherwise), pressed on
    /// where it went, with the queue held by `gate` so whatever
    /// drag-to-snap asks for waits.
    func snappedHarness(
        to action: SnapAction = .rightHalf, heldBy gate: QueueGate
    ) async throws -> (DragToSnapHarness, snapped: CGRect) {
        let harness = await DragToSnapHarness(FakeDesktop(windows: F.cascade(1)), pressing: nil, snapsDrops: true)
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.isWatching }
        let dispatcher = try #require(harness.dispatcher)
        var results = dispatcher.results().makeAsyncIterator()
        dispatcher.submit(.snap(action))
        _ = await results.next(isolation: #isolation)
        let snapped = try #require(harness.desktop.frame(of: 1))
        harness.hits.window = WindowHit(id: Self.pressed.id, owner: F.terminal.pid, frame: snapped)
        dispatcher.submit(named: "Gate") { await gate.wait() }
        return (harness, snapped)
    }

    /// The point on `frame`'s title bar where the tests grab a window.
    func titleBar(of frame: CGRect) -> CGPoint {
        CGPoint(x: frame.midX, y: frame.minY + 10)
    }

    @Test("Found being resized while the drag is under way: the drag ends at once, preview and all, and nothing snaps")
    func beingResizedEndsDrag() async throws {
        // A slow command holds the queue, so the request waits behind it.
        let gate = QueueGate()
        let (harness, snapped) = try await snappedHarness(heldBy: gate)

        // The user grabs the top edge and pulls it up. The app reports the
        // move first, and the read still finds the size from the press, so
        // it looks like a drag, and asks for the window's own size.
        await harness.startDragging(at: CGPoint(x: snapped.midX, y: snapped.minY))
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        let topEdge = CGPoint(x: 960, y: 0)
        harness.mouse.send(.dragged(topEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }

        // By the time the request runs, the window is taller: the dispatcher
        // sees it's being resized. The drag ends then, before the app has
        // reported the resize.
        let resizing = CGRect(x: snapped.minX, y: snapped.minY - 40, width: snapped.width, height: snapped.height + 40)
        harness.desktop.move(1, to: resizing)
        gate.open()
        await waitUntil { [restores = harness.restores] in restores.answers == [.beingResized] }
        #expect(harness.dragToSnap.phase == .pressed)
        #expect(harness.dragToSnap.preview == nil)

        // Let go on the top edge: nothing snaps.
        harness.mouse.send(.released(topEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }
        #expect(harness.drops.requests.isEmpty)
        #expect(harness.desktop.frame(of: 1) == resizing)
    }

    @Test("Let go on a zone before the answer: a window being resized by an edge is left as the user left it")
    func releasedOnZoneWhileBeingResized() async throws {
        // A slow command holds the queue, so the request waits behind it.
        let gate = QueueGate()
        let (harness, snapped) = try await snappedHarness(to: .bottomRight, heldBy: gate)
        var results = try #require(harness.dispatcher).results().makeAsyncIterator()

        // The user grabs the left edge and pulls it left. The app reports the
        // move first, and the read still finds the size from the press, so
        // it looks like a drag, and asks for the window's own size.
        let leftEdgeOfWindow = CGPoint(x: snapped.minX, y: snapped.midY)
        harness.mouse.send(.pressed(leftEdgeOfWindow))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        harness.mouse.send(.dragged(leftEdgeOfWindow.applying(.init(translationX: -10, y: 0))))
        harness.events.send(.windowMoved(Self.pressed.id))
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }

        // Then the app reports the resize: Ruta's or the user's, as far as
        // the drag can tell, so it carries on.
        let resized = CGRect(x: 0, y: snapped.minY, width: snapped.maxX, height: snapped.height)
        harness.desktop.move(1, to: resized)
        harness.events.send(.windowResized(Self.pressed.id))

        // Pulled on to the screen's left edge, where the left half shows,
        // and let go there before the request has run. The snap is asked
        // for at once, and queued behind the request.
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview?.zone == .leftEdge }
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [drops = harness.drops] in !drops.requests.isEmpty }
        #expect(harness.drops.requests.map(\.press) == [1])
        #expect(harness.dragToSnap.phase == .dropped)
        #expect(harness.dragToSnap.preview == nil)

        // The request runs first, and finds the window another size than at
        // the press: it's being resized. So the drop leaves it where the
        // user left it, without a sound.
        gate.open()
        let result = try #require(await results.next(isolation: #isolation))
        #expect(result == CommandResult(command: .snap(.leftHalf), outcome: .nothingToDo(.windowBeingResized)))
        #expect(result.outcome.feedback == .silent)
        #expect(harness.restores.answers == [.beingResized])
        #expect(harness.desktop.frame(of: 1) == resized)
    }

    @Test("The size request is queued before drag-to-snap moves on, so a release right behind it drops after it")
    func requestQueuedBeforeDrop() async throws {
        let gate = QueueGate()
        let (harness, snapped) = try await snappedHarness(to: .bottomRight, heldBy: gate)
        var results = try #require(harness.dispatcher).results().makeAsyncIterator()

        // The user grabs the left edge, in an app that reports the move
        // before the resize. The read finds the size from the press, so it
        // looks like a drag, with the pointer still where the button went
        // down: the window's own size is due once it's dragged far enough.
        let leftEdgeOfWindow = CGPoint(x: snapped.minX, y: snapped.midY)
        harness.mouse.send(.pressed(leftEdgeOfWindow))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        harness.events.send(.windowMoved(Self.pressed.id))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .dragging }
        #expect(harness.restores.requests.isEmpty)

        // The pointer reaches the screen's left edge, and the button comes
        // up right there: two mouse events, handled in order. The first
        // asks for the size, and the request must be queued before
        // drag-to-snap is done with it, or the release could queue its drop
        // first. Counted right after that event, before any task it
        // started has run.
        let requestsAfterAsking = harness.countSizeRequestsAfterNextPhaseChange()
        harness.mouse.send(.dragged(Self.leftEdge))
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [drops = harness.drops] in !drops.requests.isEmpty }
        await waitUntil { requestsAfterAsking.value != nil }
        #expect(requestsAfterAsking.value == 1)

        // By the time the queue moves on, the window is another size.
        let resized = CGRect(x: 0, y: snapped.minY, width: snapped.maxX, height: snapped.height)
        harness.desktop.move(1, to: resized)

        // The request runs first, so the drop knows the press was a resize.
        gate.open()
        let result = try #require(await results.next(isolation: #isolation))
        #expect(result.outcome == .nothingToDo(.windowBeingResized))
        #expect(harness.restores.answers == [.beingResized])
        #expect(harness.desktop.frame(of: 1) == resized)
    }

    @Test("Let go on a zone before the answer, then pressed again elsewhere: the drop was queued, so it still snaps")
    func pressedAgainAfterDrop() async throws {
        let gate = QueueGate()
        let (harness, snapped) = try await snappedHarness(to: .bottomRight, heldBy: gate)
        var results = try #require(harness.dispatcher).results().makeAsyncIterator()

        // Dragged by the title bar to the left edge, and let go there before
        // the request has run.
        await harness.startDragging(at: titleBar(of: snapped))
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        let preview = try #require(harness.dragToSnap.preview)
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [drops = harness.drops] in drops.requests.count == 1 }

        // The user clicks on the desktop before the queue moves on.
        harness.hits.window = nil
        harness.mouse.send(.pressed(Self.middle))
        harness.mouse.send(.released(Self.middle))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }

        // The request belongs to a press that's over, so it leaves the size
        // be; the drop runs as it was queued.
        gate.open()
        #expect(await results.next(isolation: #isolation)?.command == .snap(.leftHalf))
        #expect(harness.restores.answers == [.declined])
        #expect(harness.desktop.frame(of: 1) == preview.frame)
    }

    @Test("Let go on a zone while being resized, then pressed again before the request ran: still left be")
    func pressedAgainAfterDropWhileBeingResized() async throws {
        let gate = QueueGate()
        let (harness, snapped) = try await snappedHarness(to: .bottomRight, heldBy: gate)
        var results = try #require(harness.dispatcher).results().makeAsyncIterator()

        // The user pulls the left edge, in an app that reports the move
        // before the resize, to the screen's left edge, and lets go there.
        let leftEdgeOfWindow = CGPoint(x: snapped.minX, y: snapped.midY)
        harness.mouse.send(.pressed(leftEdgeOfWindow))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        harness.mouse.send(.dragged(leftEdgeOfWindow.applying(.init(translationX: -10, y: 0))))
        harness.events.send(.windowMoved(Self.pressed.id))
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        let resized = CGRect(x: 0, y: snapped.minY, width: snapped.maxX, height: snapped.height)
        harness.desktop.move(1, to: resized)
        harness.mouse.send(.dragged(Self.leftEdge))
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [drops = harness.drops] in !drops.requests.isEmpty }

        // Then clicks on the desktop before the queue moves on.
        harness.hits.window = nil
        harness.mouse.send(.pressed(Self.middle))
        harness.mouse.send(.released(Self.middle))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }

        // The request no longer belongs to the latest press, but it still
        // reads the window and finds it was being resized, so the drop
        // leaves it be.
        gate.open()
        let result = try #require(await results.next(isolation: #isolation))
        #expect(result.outcome == .nothingToDo(.windowBeingResized))
        #expect(harness.restores.answers == [.beingResized])
        #expect(harness.desktop.frame(of: 1) == resized)
    }

    @Test("Dropped on a zone, then resized by the next press before the request ran: the window keeps the new size")
    func resizedByLaterPress() async throws {
        let gate = QueueGate()
        let (harness, snapped) = try await snappedHarness(to: .bottomRight, heldBy: gate)
        var results = try #require(harness.dispatcher).results().makeAsyncIterator()

        // Press 1 drags the window by its title bar to the left edge, a real
        // drag, and lets go there before the queue has moved on.
        await harness.startDragging(at: titleBar(of: snapped))
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        let dragged = CGRect(origin: CGPoint(x: 0, y: snapped.minY), size: snapped.size)
        harness.desktop.move(1, to: dragged)
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [drops = harness.drops] in drops.requests.map(\.press) == [1] }

        // Press 2 pulls the window's right edge out. That doesn't move the
        // window, so drag-to-snap leaves the press alone.
        harness.hits.window = WindowHit(id: Self.pressed.id, owner: F.terminal.pid, frame: dragged)
        harness.mouse.send(.pressed(CGPoint(x: dragged.maxX, y: dragged.midY)))
        let widened = CGRect(x: dragged.minX, y: dragged.minY, width: dragged.width + 300, height: dragged.height)
        harness.desktop.move(1, to: widened)
        harness.mouse.send(.released(CGPoint(x: widened.maxX, y: widened.midY)))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }

        // Press 1's request runs first and reads the window as it is now:
        // another size than at press 1. The verdict goes by that, whoever
        // resized it, so press 1's drop is skipped. Snapping now would undo
        // the size press 2 gave the window, the user's latest.
        gate.open()
        let result = try #require(await results.next(isolation: #isolation))
        #expect(result == CommandResult(command: .snap(.leftHalf), outcome: .nothingToDo(.windowBeingResized)))
        #expect(harness.restores.answers == [.beingResized])
        #expect(harness.desktop.frame(of: 1) == widened)
    }

    @Test("Let go on a zone before the answer, then a hotkey: the hotkey runs last, as it came last")
    func hotkeyAfterDrop() async throws {
        let gate = QueueGate()
        let (harness, snapped) = try await snappedHarness(to: .bottomRight, heldBy: gate)
        let dispatcher = try #require(harness.dispatcher)
        var results = dispatcher.results().makeAsyncIterator()

        await harness.startDragging(at: titleBar(of: snapped))
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [drops = harness.drops] in drops.requests.count == 1 }

        // Ctrl+Opt+Right, pressed after letting go.
        dispatcher.submit(.snap(.rightHalf))

        gate.open()
        #expect(await results.next(isolation: #isolation)?.command == .snap(.leftHalf))
        #expect(await results.next(isolation: #isolation)?.command == .snap(.rightHalf))
        let planner = SnapPlanner(gaps: GapOptions(), options: SnapOptions())
        let rightHalf = planner.frame(for: .rightHalf, variant: 0, window: snapped, on: F.mainDisplay)
        #expect(harness.desktop.frame(of: 1) == rightHalf)
    }

    @Test("Declined for another reason (a hotkey moved the window first): the drop still snaps")
    func otherDeclineStillDrops() async throws {
        let gate = QueueGate()
        let (harness, snapped) = try await snappedHarness(to: .bottomRight, heldBy: gate)
        let dispatcher = try #require(harness.dispatcher)
        var results = dispatcher.results().makeAsyncIterator()

        // The user presses Ctrl+Opt+Return just as the drag begins, so it's
        // queued ahead of the request.
        dispatcher.submit(.snap(.maximize))
        await harness.startDragging(at: titleBar(of: snapped))
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        harness.mouse.send(.dragged(Self.leftEdge))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        let preview = try #require(harness.dragToSnap.preview)
        harness.mouse.send(.released(Self.leftEdge))
        await waitUntil { [drops = harness.drops] in drops.requests.count == 1 }

        // Maximizing made the window another size than at the press, but it
        // also moved it from where Ruta left it then. The request declines
        // for that, which says nothing about whether the press was a drag,
        // so the drop snaps the window.
        gate.open()
        #expect(await results.next(isolation: #isolation)?.command == .snap(.maximize))
        let drop = try #require(await results.next(isolation: #isolation))
        #expect(drop.command == .snap(.leftHalf))
        #expect(harness.restores.answers == [.declined])
        #expect(harness.desktop.frame(of: 1) == preview.frame)
    }

    @Test("A request held up until the user presses again leaves the window be")
    func staleRequestSkipped() async throws {
        let gate = QueueGate()
        let (harness, snapped) = try await snappedHarness(heldBy: gate)
        let titleBar = titleBar(of: snapped)
        await harness.startDragging(at: titleBar)
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        harness.mouse.send(.released(Self.middle))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }

        // The user presses on the window again before the request has run.
        harness.mouse.send(.pressed(titleBar))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .pressed }
        gate.open()
        await waitUntil { [restores = harness.restores] in restores.answers == [.declined] }
        #expect(harness.desktop.frame(of: 1) == snapped)
    }

    @Test("A request whose press has only ended, let go before it ran, still gives the size back")
    func endedPressStillRestores() async throws {
        let gate = QueueGate()
        let (harness, snapped) = try await snappedHarness(heldBy: gate)
        await harness.startDragging(at: titleBar(of: snapped))
        await waitUntil { [restores = harness.restores] in !restores.requests.isEmpty }
        harness.mouse.send(.released(Self.middle))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.phase == .idle }

        gate.open()
        await waitUntil { [restores = harness.restores] in restores.answers == [.resized] }
        #expect(harness.desktop.frame(of: 1)?.size == Self.windowFrame.size)
    }

    // MARK: The preview and the drop agree

    /// Gaps of 8 points everywhere: some gap, so the preview and the drop
    /// both have to apply it.
    nonisolated static let eightPointGaps = GapOptions(inner: 8, screenEdge: EdgeInsets(all: 8))

    @Test(
        "The window lands exactly where the preview showed",
        // Gaps are given explicitly: the defaults are none, and with no gaps
        // the preview and the drop would agree even if one of them ignored
        // the gaps. The last case is the no-gaps contrast.
        arguments: [
            (CGPoint(x: 0, y: 540), Self.eightPointGaps),
            (CGPoint(x: 960, y: 0), Self.eightPointGaps),
            (CGPoint(x: 1919, y: 1079), Self.eightPointGaps),
            (CGPoint(x: 0, y: 540), GapOptions(inner: 20, screenEdge: EdgeInsets(all: 30))),
            (CGPoint(x: 1919, y: 0), GapOptions.none),
        ])
    func landsWherePreviewed(at point: CGPoint, gaps: GapOptions) async throws {
        let harness = await DragToSnapHarness(
            FakeDesktop(windows: F.cascade(1)), pressing: Self.pressed, config: RutaConfig(gaps: gaps),
            snapsDrops: true)
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.isWatching }
        let results = try #require(harness.dispatcher).results()

        await harness.startDragging(at: Self.titleBar)
        // Dragged on, so the window is no longer where it was read.
        harness.desktop.move(1, to: Self.windowFrame.offsetBy(dx: point.x - Self.titleBar.x, dy: 200))
        harness.mouse.send(.dragged(point))
        await waitUntil { [dragToSnap = harness.dragToSnap] in dragToSnap.preview != nil }
        let preview = try #require(harness.dragToSnap.preview)

        harness.mouse.send(.released(point))
        for await result in results {
            #expect(result.command == .snap(preview.zone.action))
            break
        }
        #expect(harness.desktop.frame(of: 1) == preview.frame)
    }
}
