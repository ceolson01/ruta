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
///   (through `perform`), so it runs like a snap command.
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
/// once per drag, to learn whether Ruta may snap it. Nothing else is read
/// while the window is dragged.
///
/// ## Settings
/// The zones and gaps are read when a drag begins, so a change in Settings
/// applies from the next drag; the dispatcher reads them again for the snap.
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

    @ObservationIgnored private var tracker = DragSnapTracker()
    /// The zone ``preview`` was made for, so the preview is only worked out
    /// again when the pointer enters another zone, not on every move.
    @ObservationIgnored private var previewedZone: SnapZoneHit?
    /// Follows the settings and access that decide whether to watch, while
    /// started.
    @ObservationIgnored private var settingUpdates: Task<Void, Never>?
    /// Consume the mouse and window events while watching.
    @ObservationIgnored private var listeners: [Task<Void, Never>] = []
    @ObservationIgnored private let logger = Logger.ruta(.events)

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
    ///     ``CommandDispatcher/submit(_:)-(WindowSnapRequest)``.
    public init(
        mouse: any MouseEventSource, windowsUnderPointer: any WindowHitTesting, windows: any WindowProviding,
        screens: any ScreenProviding, events: any SystemEventSource, accessibility: AccessibilityStatus,
        configuration: ConfigController, perform: @escaping @MainActor (WindowSnapRequest) -> Void
    ) {
        self.mouse = mouse
        self.windowsUnderPointer = windowsUnderPointer
        self.windows = windows
        self.screens = screens
        self.events = events
        self.accessibility = accessibility
        self.configuration = configuration
        self.perform = perform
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
        switch event {
        case .pressed(let point): handle(.pressed(at: point, on: windowsUnderPointer.window(at: point)))
        case .dragged(let point): handle(.dragged(to: point))
        case .released(let point): handle(.released(at: point))
        }
    }

    private func receive(_ event: SystemEvent) {
        switch event {
        case .windowMoved(let id):
            handle(.windowMoved(id))
        case .windowResized(let id), .windowMinimized(let id), .windowDestroyed(let id):
            handle(.windowChanged(id))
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
        }
        let hovered = tracker.hovered
        guard hovered?.hit != previewedZone else { return }
        previewedZone = hovered?.hit
        preview = hovered.flatMap { makePreview(of: $0.window, in: $0.hit) }
    }

    /// The frame `window` would get dropped on `hit`: the zone's action on
    /// that display, planned exactly as the dispatcher will plan it.
    private func makePreview(of window: WindowSnapshot, in hit: SnapZoneHit) -> SnapPreview? {
        let config = configuration.config
        let planner = SnapPlanner(gaps: config.gaps, options: config.snap)
        guard let frame = planner.frame(for: hit.zone.action, variant: 0, window: window.frame, on: hit.display) else {
            return nil
        }
        return SnapPreview(frame: frame, display: hit.display, zone: hit.zone, window: window.id)
    }

    // MARK: Reading

    /// Reads the window that started moving, and the displays and zones,
    /// then reports back to the tracker.
    private func read(_ hit: WindowHit, forPress press: Int) {
        let windows = windows
        let screens = screens
        let configuration = configuration
        Task { [weak self] in
            let window = await Self.snappableWindow(
                hit, from: windows, ignoring: Set(configuration.config.ignoredBundleIDs))
            let zones = DropZones(
                layout: await screens.currentLayout(), enabled: configuration.config.snap.snapAreas.enabledZones)
            self?.handle(.windowRead(DragSnapTracker.WindowRead(press: press, window: window, zones: zones)))
        }
    }

    /// The window `hit` names, read fresh, if Ruta may snap it: eligible for
    /// layout (a standard window, not minimized or full screen) and not an
    /// ignored app's. Reads only that window's app.
    static func snappableWindow(
        _ hit: WindowHit, from windows: any WindowProviding, ignoring ignored: Set<String>
    ) async -> WindowSnapshot? {
        // Without access there's nothing to snap; an app that refuses Ruta
        // is simply left out of the list.
        let appWindows = (try? await windows.eligibleWindows(ownedBy: [hit.owner])) ?? []
        guard let window = appWindows.first(where: { $0.id == hit.id }) else { return nil }
        if let bundleID = window.app.bundleID, ignored.contains(bundleID) {
            return nil
        }
        return window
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
