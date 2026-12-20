import CoreGraphics
import RutaCore

/// Follows each press of the left mouse button and decides whether it's a
/// window being dragged onto a snap zone, and dropped there.
///
/// A pure state machine: ``DragToSnap`` feeds it what happens (``Input``),
/// one input at a time, and carries out the occasional ``Effect`` it asks
/// for. It reads nothing itself, so tests drive it with plain values.
///
/// ## From a press to a drop
/// 1. **Pressed.** The button goes down on a window (``WindowHit``, found
///    by the window server) or on something else.
/// 2. The pressed window **moves**: Accessibility reports
///    ``SystemEvent/windowMoved(_:)`` for it while the button is down. That
///    is what tells a drag from a plain click, and from dragging anything
///    else (text, a file, a slider). The tracker asks for the window to be
///    read (``Effect/readWindow(_:press:)``), to learn whether Ruta may snap
///    it and whether it has a size to get back, and for the zones and
///    displays as they are now.
/// 3. **Dragging.** The read says it's a window Ruta may snap, its size
///    hasn't changed, and the button is still down. If the read also found
///    a size to give back, the tracker asks for that now (see "Dragged
///    away" below). From here on only the pointer matters: each
///    ``MouseEvent/dragged(_:)`` is hit-tested against the zones
///    (``SnapZoneHitTest``), a pure calculation, so no window is read again
///    during the drag.
/// 4. **Over** a zone: the pointer is in one, and ``DragToSnap`` shows
///    where the window would go.
/// 5. **Dropped.** The button comes up inside a zone: the tracker asks for
///    the window to be snapped there (``Effect/snap(_:)``). Released
///    anywhere else, the press simply ends.
///
/// ## Dragged away
/// A window Ruta snapped or tiled, still exactly where Ruta left it when the
/// button went down, gets its own size back as soon as step 3 confirms the
/// drag, as with macOS's own tiling. The read carries that size
/// (``WindowRead/restoreSize``): the size the window had before Ruta moved
/// it, or nil when there's none, or the setting is off. The tracker asks
/// for it (``Effect/restoreSize(_:)``), with the press point, so the point
/// the user grabbed stays under the pointer. Then, for the rest of the drag:
/// - The drag's snapshot of the window has that size, so a preview of an
///   action that depends on the window's size shows what the drop will do.
/// - Ruta's resize reports the window resized. That doesn't end the drag
///   (see "Not a drag"): the drag expects it, and ignores its window's
///   resizes from then on.
///
/// ## A quick flick
/// The read in step 2 takes a moment, and a user who flicks a window into a
/// corner can let go before it's back. The release doesn't end the press
/// then: it waits for the read (``State/releasedDuringRead(_:at:)``). If the
/// read confirms a window Ruta may snap, still the same size, the release
/// point is hit-tested just as it would have been at the end of a drag, and
/// a release in a zone snaps the window there, at the zone's size. A
/// release anywhere else still dragged the window away, so it gets its own
/// size back if it has one. Otherwise the press ends.
///
/// ## Not a drag
/// Resizing a window by its left or top edge moves it too, so a move alone
/// isn't enough. A press stops being a candidate (it stays pressed, with no
/// window, until the button comes up) when its window is resized,
/// minimized or closed, or when the read finds the window's size changed
/// since the press. A drag by the title bar never changes the size.
/// Checking both covers apps that report a resize late, or not until it
/// ends. A press on a window Ruta may not snap (a panel, an ignored app's
/// window) ends up the same way. The one resize that doesn't end a drag is
/// Ruta's own, giving the window its size back: it comes only after the
/// drag was confirmed, and the drag knows to expect it.
///
/// ## Late answers
/// Reading the window takes a moment, and the user may have let go and
/// pressed again meanwhile. Each press has a number, and a read for any
/// press but the current one is ignored, even one whose release was waiting
/// for it: a new press means the user has moved on.
struct DragSnapTracker {
    /// Where the current press is.
    enum State: Hashable {
        /// No press yet, or the last one ended without a drop.
        case idle
        /// The button is down, and no window Ruta may snap is being dragged
        /// (yet).
        case pressed(Press)
        /// The button came up at a point while the pressed window was still
        /// being read. The read decides whether that release snaps it: see
        /// "A quick flick" above.
        case releasedDuringRead(Press, at: CGPoint)
        /// A window Ruta may snap is being dragged, with the pointer outside
        /// every zone.
        case dragging(Drag)
        /// A window Ruta may snap is being dragged with the pointer in a zone.
        case over(SnapZoneHit, Drag)
        /// The last press dropped a window on a zone, asking for this snap.
        case dropped(WindowSnapRequest)
    }

    /// The state's name alone, for tests and diagnostics.
    enum Phase: Hashable, Sendable {
        case idle, pressed, releasedDuringRead, dragging, over, dropped
    }

    /// A press that hasn't become a drag Ruta acts on.
    struct Press: Hashable {
        /// Counts presses, so a read meant for an earlier one is ignored.
        let number: Int
        /// Where the button went down: the point the user grabbed the
        /// window by, which a drag keeps under the pointer.
        let point: CGPoint
        /// The window the press landed on: the one a drag would move. Nil
        /// when it landed on none, or once the press turned out not to be a
        /// drag Ruta acts on.
        var window: WindowHit?
        /// Whether the window has moved and is being read.
        var isReadingWindow = false
        /// Where the pointer is now.
        var pointer: CGPoint
    }

    /// A window Ruta may snap, being dragged.
    struct Drag: Hashable {
        /// The window, as read when the drag began, with its own size if it
        /// is getting that back (``isRestoringSize``).
        let window: WindowSnapshot
        /// The window's frame when the button went down, before the drag
        /// moved it. Undo and Restore return the window there.
        let frameBeforeDrag: CGRect
        /// Where the button went down.
        let pressPoint: CGPoint
        /// Whether Ruta is giving the window its own size back
        /// (``Effect/restoreSize(_:)``). Ruta's resize reports the window
        /// resized, which must not end the drag, so the drag ignores its
        /// window's resizes while this is true.
        let isRestoringSize: Bool
        /// Where the window can be dropped.
        var zones: DropZones
        /// Where the pointer is now.
        var pointer: CGPoint
    }

    /// Something that happened.
    enum Input: Hashable {
        /// The left button went down at a point, on a window or on none.
        case pressed(at: CGPoint, on: WindowHit?)
        /// The pointer moved with the button down.
        case dragged(to: CGPoint)
        /// The button came up.
        case released(at: CGPoint)
        /// Accessibility reported that a window moved.
        case windowMoved(WindowID)
        /// Accessibility reported that a window was resized: something a
        /// window dragged by its title bar never does, unless Ruta is giving
        /// it its own size back.
        case windowResized(WindowID)
        /// Accessibility reported that a window was minimized or closed: a
        /// window being dragged is gone, so the drag is over.
        case windowMinimizedOrClosed(WindowID)
        /// The answer to ``Effect/readWindow(_:press:)``.
        case windowRead(WindowRead)
        /// The displays were read again after they changed mid-drag.
        case displaysRead(ScreenLayout)
    }

    /// What reading a moving window found.
    struct WindowRead: Hashable {
        /// The press the read was for.
        let press: Int
        /// The window, if a drop may snap it (``SnapDropRules``): eligible
        /// for layout, and not an ignored app's. Nil otherwise, or if it
        /// couldn't be read.
        let window: WindowSnapshot?
        /// The displays and zones as they are now.
        let zones: DropZones
        /// The size the window gets back as it's dragged away
        /// (``CommandDispatcher/sizeToRestore(for:at:)``, asked with its
        /// frame at the press). Nil when it has none to get back, or the
        /// setting is off.
        let restoreSize: CGSize?

        /// What a read for press `press` found.
        init(press: Int, window: WindowSnapshot?, zones: DropZones, restoreSize: CGSize? = nil) {
            self.press = press
            self.window = window
            self.zones = zones
            self.restoreSize = restoreSize
        }
    }

    /// Something for ``DragToSnap`` to do.
    enum Effect: Hashable {
        /// Read the window that started moving during press `press`, then
        /// report back with ``Input/windowRead(_:)``.
        case readWindow(WindowHit, press: Int)
        /// Give the window being dragged away its own size back.
        case restoreSize(RestoreSizeRequest)
        /// Snap the dropped window.
        case snap(WindowSnapRequest)
    }

    /// How a window's size may differ between the window server's report
    /// at the press and Accessibility's at the read, and still count as the
    /// same: both report whole points, so anything more is a resize.
    static let sizeTolerance: CGFloat = 0.5

    /// Finds the zone under the pointer.
    let hitTest: SnapZoneHitTest
    private(set) var state = State.idle
    /// How many presses there have been.
    private var pressCount = 0

    /// A tracker that finds zones with `hitTest`.
    init(hitTest: SnapZoneHitTest = .standard) {
        self.hitTest = hitTest
    }

    /// The state's name.
    var phase: Phase {
        switch state {
        case .idle: .idle
        case .pressed: .pressed
        case .releasedDuringRead: .releasedDuringRead
        case .dragging: .dragging
        case .over: .over
        case .dropped: .dropped
        }
    }

    /// The zone the dragged window is over, and the window, when there is one.
    var hovered: (hit: SnapZoneHit, window: WindowSnapshot)? {
        guard case .over(let hit, let drag) = state else { return nil }
        return (hit, drag.window)
    }

    /// Whether a window Ruta may snap is being dragged.
    var isDragging: Bool {
        switch state {
        case .dragging, .over: true
        case .idle, .pressed, .releasedDuringRead, .dropped: false
        }
    }

    /// Forgets the current press, as if the button had come up outside every
    /// zone. Reads still on their way are ignored when they arrive.
    mutating func cancel() {
        state = .idle
    }

    /// Takes in one thing that happened and says what to do about it.
    mutating func handle(_ input: Input) -> Effect? {
        if case .pressed(let point, let window) = input {
            pressCount += 1
            state = .pressed(Press(number: pressCount, point: point, window: window, pointer: point))
            return nil
        }
        switch state {
        case .idle, .dropped:
            // Only a new press matters, handled above. Moves and releases
            // here belong to no press Ruta saw begin.
            return nil
        case .pressed(let press):
            return handle(input, during: press)
        case .releasedDuringRead(let press, let point):
            return handle(input, releasedDuring: press, at: point)
        case .dragging(let drag), .over(_, let drag):
            return handle(input, during: drag)
        }
    }

    // MARK: Pressed

    private mutating func handle(_ input: Input, during press: Press) -> Effect? {
        var press = press
        switch input {
        case .pressed:
            return nil  // Handled in handle(_:).
        case .dragged(let point):
            press.pointer = point
            state = .pressed(press)
        case .released(let point):
            // Let go before the read is back: a quick flick. The read still
            // decides, so the release waits for it. With no read under way
            // (a plain click, or a press that isn't a drag), the press ends.
            state = press.isReadingWindow ? .releasedDuringRead(press, at: point) : .idle
        case .windowMoved(let id):
            guard let window = press.window, window.id == id, !press.isReadingWindow else { return nil }
            press.isReadingWindow = true
            state = .pressed(press)
            return .readWindow(window, press: press.number)
        case .windowResized(let id), .windowMinimizedOrClosed(let id):
            // Ruta asks for no resize before the drag is confirmed, so a
            // resize now is the user's, by an edge or corner. A window
            // minimized or closed isn't being dragged at all.
            guard press.window?.id == id else { return nil }
            state = .pressed(press.abandoned)
        case .windowRead(let read):
            guard read.press == press.number, press.isReadingWindow else { return nil }
            guard let drag = drag(confirmedBy: read, for: press) else {
                state = .pressed(press.abandoned)
                return nil
            }
            return startDragging(drag, restoring: read.restoreSize)
        case .displaysRead:
            break  // The displays are read along with the window.
        }
        return nil
    }

    // MARK: Released during the read

    /// The button is up, so only the read matters now: it either confirms
    /// the drag, and the release at `point` drops the window, or ends the
    /// press.
    private mutating func handle(_ input: Input, releasedDuring press: Press, at point: CGPoint) -> Effect? {
        switch input {
        case .pressed:
            return nil  // Handled in handle(_:).
        case .windowRead(let read):
            guard read.press == press.number else { return nil }
            guard let drag = drag(confirmedBy: read, for: press) else {
                state = .idle
                return nil
            }
            if let snap = drop(drag, at: point) {
                // Let go in a zone: the snap gives the window the zone's
                // size, so there's no size of its own to give back first.
                return snap
            }
            // Let go outside every zone: the window was still dragged away
            // from where Ruta placed it, so it gets its own size back.
            guard read.restoreSize != nil else { return nil }
            return .restoreSize(drag.restoreSizeRequest)
        case .windowResized(let id), .windowMinimizedOrClosed(let id):
            // Resized, minimized or closed before the read was back: it
            // wasn't a drag by the title bar after all. Ruta hasn't asked
            // for a resize of its own yet, so the resize isn't Ruta's.
            guard press.window?.id == id else { return nil }
            state = .idle
        case .dragged, .released, .windowMoved, .displaysRead:
            break  // The button is up; nothing but the read is awaited.
        }
        return nil
    }

    // MARK: Dragging

    private mutating func handle(_ input: Input, during drag: Drag) -> Effect? {
        var drag = drag
        switch input {
        case .pressed:
            return nil  // Handled in handle(_:).
        case .dragged(let point):
            drag.pointer = point
            state = place(drag)
        case .released(let point):
            return drop(drag, at: point)
        case .windowResized(let id):
            // Ruta giving the window its own size back resizes it, and that
            // must not end the drag. Any other resize isn't a drag by the
            // title bar.
            guard id == drag.window.id, !drag.isRestoringSize else { return nil }
            state = abandon(drag)
        case .windowMinimizedOrClosed(let id):
            guard id == drag.window.id else { return nil }
            state = abandon(drag)
        case .displaysRead(let layout):
            drag.zones.layout = layout
            state = place(drag)
        case .windowMoved, .windowRead:
            break  // The window is expected to move; it was read already.
        }
        return nil
    }

    /// The drag `read` confirms for `press`: the read found the pressed
    /// window, Ruta may snap it, and its size hasn't changed since the
    /// press. Nil when the read says otherwise.
    private func drag(confirmedBy read: WindowRead, for press: Press) -> Drag? {
        guard let pressed = press.window, let window = read.window, window.id == pressed.id,
            Self.isSameSize(window.frame.size, pressed.frame.size)
        else { return nil }
        return Drag(
            window: window, frameBeforeDrag: pressed.frame, pressPoint: press.point, isRestoringSize: false,
            zones: read.zones, pointer: press.pointer)
    }

    /// Follows the confirmed `drag` from here on, first asking for the
    /// window's own size back when the read found one (`restoreSize`): see
    /// "Dragged away" above.
    private mutating func startDragging(_ drag: Drag, restoring restoreSize: CGSize?) -> Effect? {
        guard let restoreSize else {
            state = place(drag)
            return nil
        }
        let request = drag.restoreSizeRequest
        state = place(drag.restoring(restoreSize, grabbedAt: request.grabOffset))
        return .restoreSize(request)
    }

    /// The press `drag` turns back into when it turns out not to be a drag
    /// Ruta acts on: still pressed, with no window, until the button comes
    /// up.
    private func abandon(_ drag: Drag) -> State {
        .pressed(Press(number: pressCount, point: drag.pressPoint, window: nil, pointer: drag.pointer))
    }

    /// Drops `drag` with the button released at `point`: asks for a snap
    /// when `point` is in a zone, and otherwise ends the press.
    private mutating func drop(_ drag: Drag, at point: CGPoint) -> Effect? {
        guard let hit = drag.zones.hit(at: point, using: hitTest) else {
            state = .idle
            return nil
        }
        let request = WindowSnapRequest(
            window: drag.window.id, owner: drag.window.app.pid, action: hit.zone.action, display: hit.display.id,
            frameBeforeDrag: drag.frameBeforeDrag)
        state = .dropped(request)
        return .snap(request)
    }

    /// Dragging, or over the zone under the pointer.
    private func place(_ drag: Drag) -> State {
        guard let hit = drag.zones.hit(at: drag.pointer, using: hitTest) else { return .dragging(drag) }
        return .over(hit, drag)
    }

    /// Whether two sizes are the same, as far as two reports of one window
    /// can tell.
    private static func isSameSize(_ lhs: CGSize, _ rhs: CGSize) -> Bool {
        abs(lhs.width - rhs.width) <= sizeTolerance && abs(lhs.height - rhs.height) <= sizeTolerance
    }
}

extension DragSnapTracker.Press {
    /// The same press, no longer a candidate for a drag.
    fileprivate var abandoned: Self {
        var press = self
        press.window = nil
        press.isReadingWindow = false
        return press
    }
}

extension DragSnapTracker.Drag {
    /// The request that gives the dragged window its own size back.
    ///
    /// It carries the window's frame and the pointer at the press, not now:
    /// the dispatcher checks the frame at the press against where Ruta left
    /// the window, and the two together say where the user grabbed it.
    fileprivate var restoreSizeRequest: RestoreSizeRequest {
        RestoreSizeRequest(
            window: window.id, owner: window.app.pid, frameAtPress: frameBeforeDrag, pressPoint: pressPoint)
    }

    /// The same drag with the window at `size`, resized around the point it
    /// was grabbed at (``DragAwayResize``) the way the dispatcher will
    /// resize it, and expecting Ruta's resize.
    ///
    /// Only the preview uses the snapshot's frame, so an action that
    /// depends on the window's size previews from the size the window is
    /// about to have. The drop reads the window again.
    fileprivate func restoring(_ size: CGSize, grabbedAt grabOffset: CGPoint) -> Self {
        let frame = DragAwayResize.frame(resizing: window.frame, to: size, grabbedAt: grabOffset)
        return Self(
            window: window.withFrame(frame), frameBeforeDrag: frameBeforeDrag, pressPoint: pressPoint,
            isRestoringSize: true, zones: zones, pointer: pointer)
    }
}

/// Where a dragged window can be dropped: the displays as they are, and the
/// zones that are turned on.
///
/// Read once, when the pressed window starts moving, so a change to the
/// zones in Settings applies from the next drag. The displays are read
/// again if they change mid-drag.
struct DropZones: Hashable {
    /// Every connected display.
    var layout: ScreenLayout
    /// The zones that are on.
    let enabled: Set<SnapZone>

    /// The zone under `point`, if any.
    func hit(at point: CGPoint, using hitTest: SnapZoneHitTest) -> SnapZoneHit? {
        hitTest.hit(at: point, in: layout, zones: enabled)
    }
}
