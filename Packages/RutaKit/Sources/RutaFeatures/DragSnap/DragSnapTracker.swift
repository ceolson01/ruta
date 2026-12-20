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
///    it, and for the zones and displays as they are now.
/// 3. **Dragging.** The read says it's a window Ruta may snap, its size
///    hasn't changed, and the button is still down. From here on only the
///    pointer matters: each ``MouseEvent/dragged(_:)`` is hit-tested
///    against the zones (``SnapZoneHitTest``), a pure calculation, so no
///    window is read again during the drag.
/// 4. **Over** a zone: the pointer is in one, and ``DragToSnap`` shows
///    where the window would go.
/// 5. **Dropped.** The button comes up inside a zone: the tracker asks for
///    the window to be snapped there (``Effect/snap(_:)``). Released
///    anywhere else, the press simply ends.
///
/// ## Not a drag
/// Resizing a window by its left or top edge moves it too, so a move alone
/// isn't enough. A press stops being a candidate (it stays pressed, with no
/// window, until the button comes up) when its window is resized,
/// minimized or closed, or when the read finds the window's size changed
/// since the press. A drag by the title bar never changes the size.
/// Checking both covers apps that report a resize late, or not until it
/// ends. A press on a window Ruta may not snap (a panel, an ignored app's
/// window) ends up the same way.
///
/// ## Late answers
/// Reading the window takes a moment, and the user may have let go and
/// pressed again meanwhile. Each press has a number, and a read for any
/// press but the current one is ignored.
struct DragSnapTracker {
    /// Where the current press is.
    enum State: Hashable {
        /// No press yet, or the last one ended without a drop.
        case idle
        /// The button is down, and no window Ruta may snap is being dragged
        /// (yet).
        case pressed(Press)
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
        case idle, pressed, dragging, over, dropped
    }

    /// A press that hasn't become a drag Ruta acts on.
    struct Press: Hashable {
        /// Counts presses, so a read meant for an earlier one is ignored.
        let number: Int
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
        /// The window, as read when the drag began.
        let window: WindowSnapshot
        /// The window's frame when the button went down, before the drag
        /// moved it. Undo and Restore return the window there.
        let frameBeforeDrag: CGRect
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
        /// Accessibility reported a window resized, minimized or closed:
        /// anything a window dragged by its title bar never does.
        case windowChanged(WindowID)
        /// The answer to ``Effect/readWindow(_:press:)``.
        case windowRead(WindowRead)
        /// The displays were read again after they changed mid-drag.
        case displaysRead(ScreenLayout)
    }

    /// What reading a moving window found.
    struct WindowRead: Hashable {
        /// The press the read was for.
        let press: Int
        /// The window, if Ruta may snap it: eligible for layout, and not an
        /// ignored app's. Nil otherwise, or if it couldn't be read.
        let window: WindowSnapshot?
        /// The displays and zones as they are now.
        let zones: DropZones
    }

    /// Something for ``DragToSnap`` to do.
    enum Effect: Hashable {
        /// Read the window that started moving during press `press`, then
        /// report back with ``Input/windowRead(_:)``.
        case readWindow(WindowHit, press: Int)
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
        case .idle, .pressed, .dropped: false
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
            state = .pressed(Press(number: pressCount, window: window, pointer: point))
            return nil
        }
        switch state {
        case .idle, .dropped:
            // Only a new press matters, handled above. Moves and releases
            // here belong to no press Ruta saw begin.
            return nil
        case .pressed(let press):
            return handle(input, during: press)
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
        case .released:
            state = .idle
        case .windowMoved(let id):
            guard let window = press.window, window.id == id, !press.isReadingWindow else { return nil }
            press.isReadingWindow = true
            state = .pressed(press)
            return .readWindow(window, press: press.number)
        case .windowChanged(let id):
            guard press.window?.id == id else { return nil }
            state = .pressed(press.abandoned)
        case .windowRead(let read):
            guard read.press == press.number, press.isReadingWindow, let pressed = press.window else { return nil }
            guard let window = read.window, window.id == pressed.id,
                Self.isSameSize(window.frame.size, pressed.frame.size)
            else {
                state = .pressed(press.abandoned)
                return nil
            }
            let drag = Drag(window: window, frameBeforeDrag: pressed.frame, zones: read.zones, pointer: press.pointer)
            state = place(drag)
        case .displaysRead:
            break  // The displays are read along with the window.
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
            drag.pointer = point
            guard let hit = drag.zones.hit(at: point, using: hitTest) else {
                state = .idle
                return nil
            }
            let request = WindowSnapRequest(
                window: drag.window.id, owner: drag.window.app.pid, action: hit.zone.action, display: hit.display.id,
                frameBeforeDrag: drag.frameBeforeDrag)
            state = .dropped(request)
            return .snap(request)
        case .windowChanged(let id):
            guard id == drag.window.id else { return nil }
            state = .pressed(Press(number: pressCount, window: nil, pointer: drag.pointer))
        case .displaysRead(let layout):
            drag.zones.layout = layout
            state = place(drag)
        case .windowMoved, .windowRead:
            break  // The window is expected to move; it was read already.
        }
        return nil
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

/// Where a dragged window can be dropped: the displays as they are, and the
/// zones that are turned on.
///
/// Read once, when a drag begins, so a change to the zones in Settings
/// applies from the next drag. The displays are read again if they change
/// mid-drag.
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
