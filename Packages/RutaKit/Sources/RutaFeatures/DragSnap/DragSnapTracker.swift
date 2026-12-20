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
///    a size to give back, the tracker asks for that once the pointer is far
///    enough from the press (see "Dragged away" below). From here on only
///    the pointer matters: each ``MouseEvent/dragged(_:)`` is hit-tested
///    against the zones (``SnapZoneHitTest``), a pure calculation, so no
///    window is read again during the drag.
/// 4. **Over** a zone: the pointer is in one, and ``DragToSnap`` shows
///    where the window would go.
/// 5. **Dropped.** The button comes up inside a zone: the tracker asks for
///    the window to be snapped there (``Effect/snap(_:)``), or, if it's
///    still waiting to hear whether Ruta gave the window its own size back,
///    asks once the answer says it may (see "Let go before the answer").
///    Released anywhere else, the press ends (once the window has asked
///    for its own size back, if it was still due to: see "Dragged away").
///
/// ## Dragged away
/// A window Ruta snapped or tiled, still where Ruta left it when the button
/// went down and at the size Ruta gave it (not one the user has made larger
/// or smaller since: see ``RestoreFrames``), gets its own size back once
/// it's really being dragged away, as with macOS's own tiling. The read
/// says whether it has one (``WindowRead/restoresSize``); the dispatcher
/// knows what size that is.
///
/// Step 3 confirming the drag isn't enough on its own: clicking a title bar
/// to bring the window forward can jitter it a point or two, and that
/// reports a move too. So the size stays *pending* until the pointer is
/// ``dragAwayDistance`` from where the button went down. The tracker asks
/// for it (``Effect/restoreSize(_:)``) on the first input that gets that
/// far: the read confirming the drag, if the pointer is there already; a
/// ``MouseEvent/dragged(_:)``; or the release, if it lands outside every
/// zone. Let go before then, or on a zone, and the window keeps its size
/// (a drop on a zone gives it the zone's anyway).
///
/// The request carries the press point, so the point the user grabbed
/// stays under the pointer. Ruta's resize then reports the window resized,
/// which mustn't end the drag (see "Not a drag"). But the dispatcher can
/// also decline: it checks the window again when the request runs, and a
/// window that's another size by then is being resized by an edge, not
/// dragged. So ``DragToSnap`` reports how it went
/// (``Input/restoreSizeFinished(press:didResize:)``), and the drag's
/// window's resizes mean:
/// - **While the answer is on its way**, either Ruta's or the user's. The
///   drag notes that one came, and carries on.
/// - **After Ruta resized the window**, Ruta's: the drag ignores them for
///   the rest of the drag, since Accessibility can report Ruta's resize
///   after the answer.
/// - **After the dispatcher declined**, the user's. If one came while the
///   answer was on its way, that was the user's too, and the drag ends then,
///   as a resize ends any drag. Otherwise the next one ends it.
///
/// The answer can come after the button is up, too: see "Let go before the
/// answer". An answer meant for an earlier press is ignored, like a late
/// read. And a request that's still waiting its turn when the user presses
/// again skips itself (``isLatest(press:)``), so it can't resize the window
/// under a later drag.
///
/// The drag keeps the window as it was read (``Drag/window``), at the size
/// it had before. Nothing the drag does depends on that size: the zones'
/// actions fill a set part of the display, whatever the window's size
/// (``SnapDropRules``), and the drop reads the window again.
///
/// ## Let go before the answer
/// The dispatcher's answer can take a while: the request waits its turn in
/// the queue, behind a slow command, say. A user who lets go on a zone
/// meanwhile can't have the snap asked for at once. The snap would queue
/// behind the request and run whatever the answer, so a decline because
/// the window is being resized by an edge would come too late: the snap
/// would wipe out the user's resize.
///
/// So the release waits for the answer
/// (``State/releasedDuringSizeRestore(_:on:)``), the way a quick flick waits
/// for the read, holding the zone found where the button came up. Displays
/// changing meanwhile don't move it. A resize of the window while it waits
/// is noted, as during the drag, and minimizing or closing the window ends
/// the press. Then the answer decides:
/// - **Ruta resized the window**: it snaps to the zone.
/// - **Declined, after a resize came** (before the release or since): the
///   resize was the user's, so the press ends with no snap, as a resize
///   ends any drag.
/// - **Declined, with no resize**: the decline had another cause (a hotkey
///   moved the window first, say), so it snaps to the zone. Like every
///   drop, the snap reads the window again when it runs, and goes by what
///   it finds then.
///
/// A release outside every zone needs no answer: there's nothing to snap,
/// so the press ends at once.
///
/// ## A quick flick
/// The read in step 2 takes a moment, and a user who flicks a window into a
/// corner can let go before it's back. The release doesn't end the press
/// then: it waits for the read (``State/releasedDuringRead(_:at:)``). If the
/// read confirms a window Ruta may snap, still the same size, the release
/// point is hit-tested just as it would have been at the end of a drag, and
/// a release in a zone snaps the window there, at the zone's size. A
/// release anywhere else, at least ``dragAwayDistance`` from the press,
/// still dragged the window away, so it gets its own size back if it has
/// one. Otherwise the press ends.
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
/// drag asked for it, and the dispatcher's answer tells the drag whether it
/// came (see "Dragged away").
///
/// ## Late answers
/// Reading the window takes a moment, and the user may have let go and
/// pressed again meanwhile. Each press has a number, and a read for any
/// press but the current one is ignored, even one whose release was waiting
/// for it: a new press means the user has moved on. The same goes for the
/// dispatcher's answer about a window's size, and for the request itself
/// (see "Dragged away").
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
        /// The button came up in a zone (the hit found there) while the
        /// dispatcher's answer about giving the dragged window its own size
        /// back was still on its way: the drag's size restore is
        /// ``Drag/SizeRestore/requested(sawResize:)``, and its pointer is
        /// where the button came up. The answer decides whether the window
        /// snaps there: see "Let go before the answer" above.
        case releasedDuringSizeRestore(Drag, on: SnapZoneHit)
        /// The last press dropped a window on a zone, asking for this snap.
        case dropped(WindowSnapRequest)
    }

    /// The state's name alone, for tests and diagnostics.
    enum Phase: Hashable, Sendable {
        case idle, pressed, releasedDuringRead, dragging, over, releasedDuringSizeRestore, dropped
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
        /// How far giving the window its own size back has got: see
        /// "Dragged away" above for what each means for a resize.
        enum SizeRestore: Hashable {
            /// The window has no size to get back, or the dispatcher
            /// declined to give it. Its resizes are the user's, so a resize
            /// ends the drag.
            case none
            /// The window has a size to get back, once the pointer is
            /// ``DragSnapTracker/dragAwayDistance`` from the press. Ruta
            /// hasn't asked for it, so a resize is still the user's.
            case pending
            /// Asked for (``Effect/restoreSize(_:)``), and the answer isn't
            /// back yet. A resize now could be Ruta's or the user's, so it
            /// doesn't end the drag; `sawResize` notes that one came, for
            /// when the answer is that Ruta didn't resize the window. A
            /// release in a zone waits for the answer: see "Let go before
            /// the answer" above.
            case requested(sawResize: Bool)
            /// Ruta resized the window. Its resizes are Ruta's from here on,
            /// so the drag ignores them.
            case given
        }

        /// The number of the press that started the drag.
        let press: Int
        /// The window, as read when the drag began.
        let window: WindowSnapshot
        /// The window's frame when the button went down, before the drag
        /// moved it. Undo and Restore return the window there.
        let frameBeforeDrag: CGRect
        /// Where the button went down.
        let pressPoint: CGPoint
        /// How far giving the window its own size back has got: see
        /// "Dragged away" above.
        var sizeRestore: SizeRestore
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
        /// The answer to ``Effect/restoreSize(_:)`` for press `press`:
        /// whether Ruta resized the window.
        case restoreSizeFinished(press: Int, didResize: Bool)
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
        /// Whether the window gets its own size back as it's dragged away
        /// (``CommandDispatcher/shouldRestoreSize(for:at:)``, asked with its
        /// frame at the press). False when it has none to get back, or the
        /// setting is off.
        let restoresSize: Bool

        /// What a read for press `press` found.
        init(press: Int, window: WindowSnapshot?, zones: DropZones, restoresSize: Bool = false) {
            self.press = press
            self.window = window
            self.zones = zones
            self.restoresSize = restoresSize
        }
    }

    /// How far the pointer must get from where the button went down, in
    /// points, before a window dragged away gets its own size back.
    ///
    /// Clicking a window's title bar to bring it forward can move it a point
    /// or two (a trackpad click rarely lands perfectly still), and
    /// Accessibility reports that as a move, which is all it takes to
    /// confirm a drag. Without a distance, that click would un-snap the
    /// window, and since the resize isn't a command, neither Undo nor
    /// Restore would bring the snapped size back. Eight points is more than
    /// a click jitters, and less than any real drag takes to get going.
    static let dragAwayDistance: CGFloat = 8

    /// Something for ``DragToSnap`` to do.
    enum Effect: Hashable {
        /// Read the window that started moving during press `press`, then
        /// report back with ``Input/windowRead(_:)``.
        case readWindow(WindowHit, press: Int)
        /// Give the window being dragged away its own size back, then report
        /// back with ``Input/restoreSizeFinished(press:didResize:)``.
        case restoreSize(RestoreSizeRequest)
        /// Snap the dropped window.
        case snap(WindowSnapRequest)
    }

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
        case .releasedDuringSizeRestore: .releasedDuringSizeRestore
        case .dropped: .dropped
        }
    }

    /// The zone the dragged window is over, and the window, when there is one.
    ///
    /// Nil once the button is up, even while a release in a zone waits for
    /// the dispatcher's answer: the drag is over, so the preview goes, just
    /// as it does when a drop's snap waits its turn in the queue.
    var hovered: (hit: SnapZoneHit, window: WindowSnapshot)? {
        guard case .over(let hit, let drag) = state else { return nil }
        return (hit, drag.window)
    }

    /// Whether a window Ruta may snap is being dragged: the button is still
    /// down.
    var isDragging: Bool {
        switch state {
        case .dragging, .over: true
        case .idle, .pressed, .releasedDuringRead, .releasedDuringSizeRestore, .dropped: false
        }
    }

    /// Whether `press` is the latest press: no other has started since. A
    /// press that has ended, its button let go, is still the latest until
    /// the next one.
    ///
    /// The dispatcher asks, through ``DragToSnap``, as it runs a request to
    /// give a window its own size back: see "Dragged away" above.
    func isLatest(press: Int) -> Bool {
        press == pressCount
    }

    /// Forgets the current press, as if the button had come up outside every
    /// zone. Reads, and answers about a window's size, still on their way
    /// are ignored when they arrive. (A request for a window's own size that
    /// was already made still runs: it's for a drag the user is still
    /// making, just no longer followed.)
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
        case .releasedDuringSizeRestore(let drag, let hit):
            return handle(input, releasedOn: hit, awaitingSizeFor: drag)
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
            return follow(drag.restoring(if: read.restoresSize))
        case .displaysRead:
            break  // The displays are read along with the window.
        case .restoreSizeFinished:
            break  // No drag to tell: the answer is for one that has ended.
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
            // Dropped just as at the end of a drag: in a zone, it snaps
            // there, at the zone's size. Anywhere else far enough from the
            // press, it was still dragged away, so it gets its own size back.
            return drop(drag.restoring(if: read.restoresSize), at: point)
        case .windowResized(let id), .windowMinimizedOrClosed(let id):
            // Resized, minimized or closed before the read was back: it
            // wasn't a drag by the title bar after all. Ruta hasn't asked
            // for a resize of its own yet, so the resize isn't Ruta's.
            guard press.window?.id == id else { return nil }
            state = .idle
        case .dragged, .released, .windowMoved, .displaysRead, .restoreSizeFinished:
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
            return follow(drag)
        case .released(let point):
            return drop(drag, at: point)
        case .windowResized(let id):
            guard id == drag.window.id else { return nil }
            switch drag.sizeRestore {
            case .none, .pending:
                // Ruta isn't resizing it, so this is the user's resize: not
                // a drag by the title bar.
                state = abandon(drag)
            case .requested:
                // Ruta's or the user's: the answer will tell.
                drag.sizeRestore = .requested(sawResize: true)
                state = place(drag)
            case .given:
                break  // Ruta's own resize, reported now or late.
            }
        case .restoreSizeFinished(let press, let didResize):
            guard press == drag.press, case .requested(let sawResize) = drag.sizeRestore else { return nil }
            if didResize {
                drag.sizeRestore = .given
                state = place(drag)
            } else if sawResize {
                // Ruta didn't resize the window, so the resize that came
                // meanwhile was the user's.
                state = abandon(drag)
            } else {
                // Nothing of Ruta's is coming: the next resize is the user's.
                drag.sizeRestore = .none
                state = place(drag)
            }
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

    // MARK: Released during the size restore

    /// The button is up in the zone `hit`, so only the dispatcher's answer
    /// about `drag`'s window matters now, and the resizes that say what a
    /// decline means: see "Let go before the answer" above.
    private mutating func handle(
        _ input: Input, releasedOn hit: SnapZoneHit, awaitingSizeFor drag: Drag
    ) -> Effect? {
        var drag = drag
        switch input {
        case .pressed:
            return nil  // Handled in handle(_:).
        case .windowResized(let id):
            // Ruta's or the user's, as during the drag: the answer will tell.
            guard id == drag.window.id else { return nil }
            drag.sizeRestore = .requested(sawResize: true)
            state = .releasedDuringSizeRestore(drag, on: hit)
        case .windowMinimizedOrClosed(let id):
            // There's no window to snap any more.
            guard id == drag.window.id else { return nil }
            state = .idle
        case .restoreSizeFinished(let press, let didResize):
            guard press == drag.press, case .requested(let sawResize) = drag.sizeRestore else { return nil }
            if !didResize && sawResize {
                // Ruta didn't resize the window, so the resize that came was
                // the user's: it was being resized by an edge, not dragged.
                state = .idle
                return nil
            }
            return snap(drag, on: hit)
        case .dragged, .released, .windowMoved, .windowRead, .displaysRead:
            break  // The button is up, and the zone was found where it came up.
        }
        return nil
    }

    /// The drag `read` confirms for `press`: the read found the pressed
    /// window, Ruta may snap it, and its size hasn't changed since the
    /// press (``FrameMatch/reportsSameSize(_:_:)``: the window server's
    /// report at the press against Accessibility's at the read). Nil when
    /// the read says otherwise.
    private func drag(confirmedBy read: WindowRead, for press: Press) -> Drag? {
        guard let pressed = press.window, let window = read.window, window.id == pressed.id,
            FrameMatch.reportsSameSize(pressed.frame.size, window.frame.size)
        else { return nil }
        return Drag(
            press: press.number, window: window, frameBeforeDrag: pressed.frame, pressPoint: press.point,
            sizeRestore: .none, zones: read.zones, pointer: press.pointer)
    }

    /// Follows `drag` with the pointer where it is now: over a zone or not.
    /// A window with its own size pending gets it once the pointer is far
    /// enough from the press: see "Dragged away" above.
    private mutating func follow(_ drag: Drag) -> Effect? {
        var drag = drag
        var effect: Effect?
        if drag.sizeRestore == .pending, drag.isDraggedAway(at: drag.pointer) {
            drag.sizeRestore = .requested(sawResize: false)
            effect = .restoreSize(drag.restoreSizeRequest)
        }
        state = place(drag)
        return effect
    }

    /// The press `drag` turns back into when it turns out not to be a drag
    /// Ruta acts on: still pressed, with no window, until the button comes
    /// up.
    private func abandon(_ drag: Drag) -> State {
        .pressed(Press(number: drag.press, point: drag.pressPoint, window: nil, pointer: drag.pointer))
    }

    /// Drops `drag` with the button released at `point`: asks for a snap
    /// when `point` is in a zone, and otherwise ends the press.
    ///
    /// A window whose own size is still pending (not yet asked for) gets it
    /// if `point` is outside every zone and far enough from the press: the
    /// release can be the first input to get that far. In a zone it
    /// doesn't: the snap gives the window the zone's size, so there's no
    /// size of its own to give back first.
    ///
    /// In a zone while the dispatcher's answer about the window's size is
    /// on its way, the snap waits for it: see "Let go before the answer"
    /// above. Outside every zone nothing waits, since nothing would snap.
    private mutating func drop(_ drag: Drag, at point: CGPoint) -> Effect? {
        guard let hit = drag.zones.hit(at: point, using: hitTest) else {
            state = .idle
            guard drag.sizeRestore == .pending, drag.isDraggedAway(at: point) else { return nil }
            return .restoreSize(drag.restoreSizeRequest)
        }
        if case .requested = drag.sizeRestore {
            var drag = drag
            drag.pointer = point
            state = .releasedDuringSizeRestore(drag, on: hit)
            return nil
        }
        return snap(drag, on: hit)
    }

    /// Asks for `drag`'s window to be snapped with the action of the zone
    /// `hit`, on its display, and ends the press there.
    private mutating func snap(_ drag: Drag, on hit: SnapZoneHit) -> Effect {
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
            press: press, window: window.id, owner: window.app.pid, frameAtPress: frameBeforeDrag,
            pressPoint: pressPoint)
    }

    /// The same drag, with its own size pending if `restoresSize`: the read
    /// found the window has one to get back.
    fileprivate func restoring(if restoresSize: Bool) -> Self {
        var drag = self
        drag.sizeRestore = restoresSize ? .pending : .none
        return drag
    }

    /// Whether the pointer at `point` is far enough from the press for the
    /// window to count as dragged away: ``DragSnapTracker/dragAwayDistance``
    /// or more, in any direction.
    fileprivate func isDraggedAway(at point: CGPoint) -> Bool {
        hypot(point.x - pressPoint.x, point.y - pressPoint.y) >= DragSnapTracker.dragAwayDistance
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
