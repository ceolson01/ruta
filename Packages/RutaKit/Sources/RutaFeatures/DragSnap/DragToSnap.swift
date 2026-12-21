import CoreGraphics
import Observation
import RutaCore
import os

/// Drag-to-snap: drag a window to a screen edge or corner, see where it will
/// go, and let go to snap it there.
///
/// ## The parts
/// - ``DragSnapTracker`` decides, one event at a time, whether a press of
///   the mouse button is a window being dragged onto a zone, and dropped.
/// - ``SnapZoneHitTest`` (RutaCore) finds the zone under the pointer.
/// - This class feeds the tracker from the ports, carries out what it asks
///   for, and publishes ``preview`` for the app to draw.
/// - The drop goes to ``CommandDispatcher`` as a ``WindowSnapRequest``
///   (through `perform`), so it runs like a snap command, in its turn.
/// - A window Ruta snapped or tiled, still at the size Ruta gave it, gets
///   its own size back once it's dragged a few points away
///   (``DragSnapTracker/dragAwayDistance``). The dispatcher, which
///   remembers where Ruta left each window and what size it had before,
///   says whether it has one to get back (`shouldRestoreSize`), and carries
///   out the ``RestoreSizeRequest`` (`restoreSize`) in the same queue as
///   commands, ahead of the drop that ends the drag, not resizing the
///   window if the user has pressed again by then. Its answer
///   (``RestoreSizeOutcome``) goes back to the tracker, which needs it to
///   tell Ruta's resize from the user's. A window found another size than
///   at the press (being resized by an edge, not dragged) ends the drag; if
///   the button was already up on a zone, the dispatcher itself skips the
///   drop, as it does for any resize since the press (see "A drop that was
///   a resize" in ``CommandDispatcher``).
/// - ``SnapDropRules`` say which windows a drop may snap and the frame one
///   gets. This class follows them for the drag and the preview, and the
///   dispatcher for the drop, so the preview always shows what the drop
///   does.
///
/// ## What it watches, and when
/// Only while Snap Areas is on and Ruta has Accessibility access (some apps
/// or all): turning either off stops the watching at once, and a drag under
/// way is forgotten. While watching it follows:
/// - the left mouse button (``MouseEventSource``): pressed, dragged,
///   released. Never the keyboard.
/// - the window events Accessibility already reports
///   (``SystemEventSource``): a window moved, resized, minimized or closed,
///   and the displays changing.
///
/// On each press it asks the window server which window the press landed on
/// (``WindowHitTesting``), a quick question that never reaches the app. Once
/// that window moves, it reads that one app's windows through Accessibility,
/// once per drag, to learn whether Ruta may snap it, and asks the
/// dispatcher whether it has a size to get back. Nothing else is read while
/// the window is dragged; giving the window its size back reads it once
/// more, in the dispatcher.
///
/// ## Settings
/// The zones and ignored apps are read once, when the window starts moving,
/// so a change to them in Settings applies from the next drag, and so is
/// whether a window dragged away gets its size back. The gaps are read each
/// time the preview is worked out, as the pointer enters a zone, and the
/// dispatcher reads everything again for the snap.
///
/// ## Signposts
/// Each drag is an interval in Instruments' Points of Interest, from the
/// moment the window counts as dragged until it's dropped or the drag ends,
/// and each mouse event is one in the `input` category, so a recording shows
/// whether handling the pointer ever falls behind it. See
/// ``OSSignposter/rutaPointsOfInterest``.
///
/// ## Lifecycle
/// Call ``start()`` once at launch and ``stop()`` when quitting; both are
/// idempotent.
@Observable
public final class DragToSnap {
    /// Where the dragged window would go if dropped now; nil while no
    /// window Ruta may snap is over a zone. The app draws it.
    public private(set) var preview: SnapPreview?
    /// Whether Ruta is watching the mouse: Snap Areas is on, Ruta has
    /// Accessibility access, and it has started.
    public private(set) var isWatching = false
    /// How far the current press has got. For tests and diagnostics.
    private(set) var phase = DragSnapTracker.Phase.idle

    @ObservationIgnored private let mouse: any MouseEventSource
    @ObservationIgnored private let windowsUnderPointer: any WindowHitTesting
    @ObservationIgnored private let windows: any WindowProviding
    @ObservationIgnored private let screens: any ScreenProviding
    @ObservationIgnored private let events: any SystemEventSource
    @ObservationIgnored private let accessibility: AccessibilityStatus
    @ObservationIgnored private let configuration: ConfigController
    @ObservationIgnored private let perform: @MainActor (WindowSnapRequest) -> Void
    @ObservationIgnored private let restoreSize: SizeRestorer
    @ObservationIgnored private let shouldRestoreSize: @MainActor (WindowID, CGRect) -> Bool

    @ObservationIgnored private var tracker = DragSnapTracker()
    /// The zone ``preview`` was made for, so the preview is only worked out
    /// again when the pointer enters another zone, not on every move.
    @ObservationIgnored private var previewedZone: SnapZoneHit?
    /// Follows the settings and access that decide whether to watch, while
    /// started.
    @ObservationIgnored private var settingUpdates: Task<Void, Never>?
    /// Consume the mouse and window events while watching.
    @ObservationIgnored private var listeners: [Task<Void, Never>] = []
    @ObservationIgnored private let logger = Logger.ruta(.input)
    @ObservationIgnored private let pointsOfInterest = OSSignposter.rutaPointsOfInterest
    @ObservationIgnored private let inputSignposter = OSSignposter.ruta(.input)
    /// The current drag's signpost interval: open while ``DragSnapTracker``
    /// says a window is being dragged (see "Signposts" above).
    @ObservationIgnored private var dragInterval: OSSignpostIntervalState?

    /// Gives a window dragged away its own size back: queues `request`,
    /// then calls `answer`, once it has run, with how it went. The
    /// dispatcher's ``CommandDispatcher/restoreSize(_:isLatestPress:answer:)``.
    ///
    /// The request must be in the queue by the time this returns, and
    /// `answer` called only after that, never from inside it. Queuing at
    /// once keeps the request ahead of the drop that ends the same press;
    /// answering after means drag-to-snap never hears the answer while it's
    /// still handling the event that asked.
    ///
    /// `isLatestPress` is a question to ask as the request runs: whether
    /// its press, by number, is still the user's latest.
    public typealias SizeRestorer =
        @MainActor (
            _ request: RestoreSizeRequest, _ isLatestPress: @escaping @MainActor @Sendable (Int) -> Bool,
            _ answer: @escaping @MainActor @Sendable (RestoreSizeOutcome) -> Void
        ) -> Void

    /// Drag-to-snap, watching through these ports once started.
    ///
    /// - Parameters:
    ///   - mouse: The left mouse button's events.
    ///   - windowsUnderPointer: Finds the window a press lands on.
    ///   - windows: Reads the dragged window once, when it starts moving.
    ///   - screens: Reads the displays when a drag begins, and when they
    ///     change during one.
    ///   - events: Accessibility's window events and display changes.
    ///   - accessibility: Whether Ruta has access; without it, nothing is
    ///     watched.
    ///   - configuration: Whether Snap Areas is on, the zones, the gaps and
    ///     the ignored apps.
    ///   - perform: Snaps a dropped window: the dispatcher's
    ///     ``CommandDispatcher/submit(_:)-(WindowSnapRequest)``, which
    ///     queues it before it returns, so it's behind the press's size
    ///     request and ahead of anything the user does next.
    ///   - restoreSize: Gives a window dragged away its own size back, and
    ///     answers how it went: the dispatcher's
    ///     ``CommandDispatcher/restoreSize(_:isLatestPress:answer:)``, which
    ///     queues the request before it returns and answers only after:
    ///     see ``SizeRestorer``. It's handed a question to ask as it runs,
    ///     whether the request's press is still the latest, so a request
    ///     held up until the user has pressed again leaves the window's size
    ///     be.
    ///   - shouldRestoreSize: Whether a window, at a frame, gets its own
    ///     size back if it's dragged away now: the dispatcher's
    ///     ``CommandDispatcher/shouldRestoreSize(for:at:)``. Asked once per
    ///     drag, as it begins, and must answer at once.
    public init(
        mouse: any MouseEventSource, windowsUnderPointer: any WindowHitTesting, windows: any WindowProviding,
        screens: any ScreenProviding, events: any SystemEventSource, accessibility: AccessibilityStatus,
        configuration: ConfigController, perform: @escaping @MainActor (WindowSnapRequest) -> Void,
        restoreSize: @escaping SizeRestorer,
        shouldRestoreSize: @escaping @MainActor (WindowID, CGRect) -> Bool
    ) {
        self.mouse = mouse
        self.windowsUnderPointer = windowsUnderPointer
        self.windows = windows
        self.screens = screens
        self.events = events
        self.accessibility = accessibility
        self.configuration = configuration
        self.perform = perform
        self.restoreSize = restoreSize
        self.shouldRestoreSize = shouldRestoreSize
    }

    /// Stops watching, so a released instance leaves no task behind and the
    /// mouse is no longer watched.
    isolated deinit {
        settingUpdates?.cancel()
        listeners.forEach { $0.cancel() }
    }

    // MARK: Lifecycle

    /// Starts following Snap Areas and Accessibility access, and watches
    /// whenever both allow it. Does nothing if already started.
    public func start() {
        guard settingUpdates == nil else { return }
        let accessibility = accessibility
        let configuration = configuration
        settingUpdates = Task { [weak self] in
            // Observations yields the current value first, then every change.
            let shouldWatch = Observations {
                accessibility.access.isGranted && configuration.config.snap.snapAreas.isEnabled
            }
            for await shouldWatch in shouldWatch {
                guard !Task.isCancelled else { return }
                self?.watch(shouldWatch)
            }
        }
    }

    /// Stops watching and following the settings.
    public func stop() {
        settingUpdates?.cancel()
        settingUpdates = nil
        watch(false)
    }

    /// Starts or stops watching the mouse and the window events.
    private func watch(_ shouldWatch: Bool) {
        guard shouldWatch != isWatching else { return }
        isWatching = shouldWatch
        if shouldWatch {
            // Subscribed here, not in the tasks, so no event after this
            // returns can be missed.
            let mouseEvents = mouse.events()
            let systemEvents = events.events()
            listeners = [
                Task { [weak self] in
                    for await event in mouseEvents {
                        // An event buffered before stopping must not land after.
                        guard !Task.isCancelled else { return }
                        self?.receive(event)
                    }
                },
                Task { [weak self] in
                    for await event in systemEvents {
                        guard !Task.isCancelled else { return }
                        self?.receive(event)
                    }
                },
            ]
            logger.info("Watching for windows dragged to snap zones")
        } else {
            // Cancelling ends the mouse stream, which stops the watching.
            listeners.forEach { $0.cancel() }
            listeners = []
            tracker.cancel()
            publishState()
            logger.info("Stopped watching for windows dragged to snap zones")
        }
    }

    // MARK: Events

    private func receive(_ event: MouseEvent) {
        // Closed with the phase the event left the press in.
        inputSignposter.withInterval("Mouse event", event.signpostDetail) {
            switch event {
            case .pressed(let point): handle(.pressed(at: point, on: windowsUnderPointer.window(at: point)))
            case .dragged(let point): handle(.dragged(to: point))
            case .released(let point): handle(.released(at: point))
            }
            return phase
        } summary: {
            "\($0)"
        }
    }

    private func receive(_ event: SystemEvent) {
        switch event {
        case .windowMoved(let id):
            handle(.windowMoved(id))
        case .windowResized(let id):
            handle(.windowResized(id))
        case .windowMinimized(let id), .windowDestroyed(let id):
            handle(.windowMinimizedOrClosed(id))
        case .displaysChanged:
            rereadDisplays()
        case .windowCreated, .windowDeminimized, .focusedWindowChanged, .applicationLaunched,
            .applicationTerminated, .applicationActivated, .applicationHidden, .applicationUnhidden,
            .activeSpaceChanged:
            break
        }
    }

    /// Hands `input` to the tracker, publishes what changed, and carries out
    /// what the tracker asks for.
    private func handle(_ input: DragSnapTracker.Input) {
        let effect = tracker.handle(input)
        publishState()
        switch effect {
        case .readWindow(let window, let press):
            read(window, forPress: press)
        case .restoreSize(let request):
            logger.info("Giving \(request.window.description, privacy: .public) its own size back as it's dragged away")
            giveSizeBack(request)
        case .snap(let request):
            logger.info(
                """
                Dropped \(request.window.description, privacy: .public) on \
                \(request.action.rawValue, privacy: .public) of \(request.display.description, privacy: .public)
                """)
            perform(request)
        case nil:
            break
        }
    }

    /// Updates ``phase`` and ``preview`` from the tracker, setting each only
    /// when it changes, so observers aren't told about every pointer move.
    private func publishState() {
        let phase = tracker.phase
        if phase != self.phase {
            self.phase = phase
            signpostDrag()
        }
        let hovered = tracker.hovered
        guard hovered?.hit != previewedZone else { return }
        previewedZone = hovered?.hit
        preview = hovered.flatMap { makePreview(of: $0.window, in: $0.hit) }
    }

    /// Opens the drag's signpost interval as a drag begins, and closes it as
    /// the drag ends: see "Signposts" above.
    private func signpostDrag() {
        if tracker.isDragging, dragInterval == nil {
            dragInterval = pointsOfInterest.beginInterval("Drag", id: pointsOfInterest.makeSignpostID())
        } else if !tracker.isDragging, let interval = dragInterval {
            let ending = phase == .dropped ? "dropped on a zone" : "ended without a drop"
            pointsOfInterest.endInterval("Drag", interval, "\(ending, privacy: .public)")
            dragInterval = nil
        }
    }

    /// The frame `window` would get dropped on `hit`: the zone's action on
    /// that display, from the rules the dispatcher snaps it with. Made from
    /// the config as it is now, as the dispatcher's will be at the drop.
    private func makePreview(of window: WindowSnapshot, in hit: SnapZoneHit) -> SnapPreview? {
        let rules = SnapDropRules(config: configuration.config)
        guard let frame = rules.frame(for: hit.zone.action, window: window.frame, on: hit.display) else {
            return nil
        }
        return SnapPreview(frame: frame, display: hit.display, zone: hit.zone, window: window.id)
    }

    // MARK: Giving the size back

    /// Asks the dispatcher to give the dragged window its own size back,
    /// then tells the tracker how that went.
    ///
    /// The tracker can't tell Ruta's resize from the user's by looking at
    /// it, so it waits for this answer: see "Dragged away" in
    /// ``DragSnapTracker``. The request is in the dispatcher's queue when
    /// this returns, so it's ahead of the drop that ends the same press. The
    /// dispatcher answers once the request has had its turn; the drag
    /// carries on meanwhile, and a release on a zone doesn't wait for the
    /// answer ("Let go before the answer"). As the request runs, the
    /// dispatcher checks with the tracker that its press is still the
    /// latest, and leaves the window's size be if the user has pressed
    /// again.
    private func giveSizeBack(_ request: RestoreSizeRequest) {
        restoreSize(
            request,
            { [weak self] press in self?.tracker.isLatest(press: press) ?? false },
            { [weak self] outcome in self?.handle(.restoreSizeFinished(press: request.press, outcome: outcome)) }
        )
    }

    // MARK: Reading

    /// Reads the window that started moving, and the displays and zones,
    /// asks the dispatcher whether the window has a size to get back, then
    /// reports back to the tracker.
    ///
    /// The window counts only if a drop may snap it (``SnapDropRules``).
    /// Whatever the reason it may not (no access, a panel, an ignored app's
    /// window), the press then stays a plain one: the dispatcher would refuse
    /// the drop for that same reason, so there's nothing to preview.
    private func read(_ hit: WindowHit, forPress press: Int) {
        // The zones and ignored apps as they are now: this drag goes by them
        // to the end.
        let config = configuration.config
        let rules = SnapDropRules(config: config)
        let windows = windows
        let screens = screens
        let shouldRestoreSize = shouldRestoreSize
        Task { [weak self] in
            let window = try? await rules.window(hit.id, ownedBy: hit.owner, from: windows)
            let zones = DropZones(layout: await screens.currentLayout(), enabled: config.snap.snapAreas.enabledZones)
            // Asked with the frame at the press: the drag has moved the
            // window since, so its frame now is never where Ruta left it.
            // Only a window the drag follows can be dragged away.
            let restoresSize = window != nil && shouldRestoreSize(hit.id, hit.frame)
            self?.handle(
                .windowRead(
                    DragSnapTracker.WindowRead(press: press, window: window, zones: zones, restoresSize: restoresSize)))
        }
    }

    /// Reads the displays again during a drag, so the zones follow a display
    /// that was plugged in, unplugged or rearranged.
    private func rereadDisplays() {
        guard tracker.isDragging else { return }
        let screens = screens
        Task { [weak self] in
            let layout = await screens.currentLayout()
            self?.handle(.displaysRead(layout))
        }
    }
}

extension MouseEvent {
    /// Which event, for its signpost. Never where: the pointer's path is
    /// nobody's business, even in a recording.
    fileprivate var signpostDetail: String {
        switch self {
        case .pressed: "pressed"
        case .dragged: "dragged"
        case .released: "released"
        }
    }
}
