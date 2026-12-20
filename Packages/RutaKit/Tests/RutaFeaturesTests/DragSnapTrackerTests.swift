import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Drag to snap: tracker")
struct DragSnapTrackerTests {
    typealias F = Fixtures
    typealias Input = DragSnapTracker.Input

    /// The window being dragged, as the window server sees it at the press.
    let pressed = WindowHit(
        id: WindowID(rawValue: 7), owner: F.terminal.pid, frame: CGRect(x: 400, y: 300, width: 700, height: 500))
    /// The same window, read through Accessibility once it has moved a little.
    var moved: WindowSnapshot {
        F.snapshot(7, at: pressed.frame.offsetBy(dx: 12, dy: 4))
    }
    let zones = DropZones(layout: ScreenLayout(displays: [F.mainDisplay]), enabled: Set(SnapZone.allCases))

    /// The title bar, where the press lands.
    let titleBar = CGPoint(x: 700, y: 310)
    let leftEdge = CGPoint(x: 0, y: 540)
    let middle = CGPoint(x: 960, y: 540)

    /// A tracker that has pressed on the window and seen it start to move,
    /// and the read it asked for.
    func trackerReadingWindow() -> DragSnapTracker {
        var tracker = DragSnapTracker()
        _ = tracker.handle(.pressed(at: titleBar, on: pressed))
        _ = tracker.handle(.dragged(to: titleBar.applying(.init(translationX: 12, y: 4))))
        _ = tracker.handle(.windowMoved(pressed.id))
        return tracker
    }

    /// A tracker dragging the window, with the pointer in the middle.
    func trackerDragging() -> DragSnapTracker {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones)))
        return tracker
    }

    // MARK: Not a drag

    @Test("A plain click does nothing")
    func plainClick() {
        var tracker = DragSnapTracker()
        #expect(tracker.handle(.pressed(at: titleBar, on: pressed)) == nil)
        #expect(tracker.phase == .pressed)
        #expect(tracker.handle(.released(at: titleBar)) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("Dragging without any window moving never snaps")
    func dragWithoutMove() {
        var tracker = DragSnapTracker()
        _ = tracker.handle(.pressed(at: titleBar, on: pressed))
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.phase == .pressed)
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("Another window moving doesn't count")
    func otherWindowMoves() {
        var tracker = DragSnapTracker()
        _ = tracker.handle(.pressed(at: titleBar, on: pressed))
        #expect(tracker.handle(.windowMoved(WindowID(rawValue: 99))) == nil)
        #expect(tracker.phase == .pressed)
    }

    @Test("A press on no window ignores every move")
    func pressOnNothing() {
        var tracker = DragSnapTracker()
        _ = tracker.handle(.pressed(at: middle, on: nil))
        #expect(tracker.handle(.windowMoved(pressed.id)) == nil)
    }

    @Test("A resize reported before the read ends the press as a candidate")
    func resizeBeforeRead() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.windowChanged(pressed.id))
        _ = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones)))
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.phase == .pressed)
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
    }

    @Test("A size changed since the press is a resize, not a drag")
    func sizeChangedAtRead() {
        var tracker = trackerReadingWindow()
        let resized = F.snapshot(7, at: CGRect(x: 380, y: 300, width: 720, height: 500))
        _ = tracker.handle(.windowRead(.init(press: 1, window: resized, zones: zones)))
        #expect(tracker.phase == .pressed)
        // Later moves don't start another read.
        #expect(tracker.handle(.windowMoved(pressed.id)) == nil)
    }

    @Test("A window Ruta may not snap is never dragged")
    func notSnappable() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.windowRead(.init(press: 1, window: nil, zones: zones)))
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.phase == .pressed)
    }

    @Test("A resize during the drag ends it, preview and all")
    func resizeDuringDrag() {
        var tracker = trackerDragging()
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.phase == .over)
        _ = tracker.handle(.windowChanged(pressed.id))
        #expect(tracker.phase == .pressed)
        #expect(tracker.hovered == nil)
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
    }

    @Test("Another window changing during the drag doesn't matter")
    func otherWindowChanges() {
        var tracker = trackerDragging()
        _ = tracker.handle(.windowChanged(WindowID(rawValue: 99)))
        #expect(tracker.phase == .dragging)
    }

    // MARK: Dragging

    @Test("The pressed window moving asks for it to be read, once")
    func readsOnce() {
        var tracker = DragSnapTracker()
        _ = tracker.handle(.pressed(at: titleBar, on: pressed))
        #expect(tracker.handle(.windowMoved(pressed.id)) == .readWindow(pressed, press: 1))
        #expect(tracker.handle(.windowMoved(pressed.id)) == nil)
    }

    @Test("Once read, the window is dragged, with the pointer outside every zone")
    func dragging() {
        let tracker = trackerDragging()
        #expect(tracker.phase == .dragging)
        #expect(tracker.isDragging)
    }

    @Test("Moving the pointer into a zone and out again")
    func overAndOut() {
        var tracker = trackerDragging()
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.phase == .over)
        #expect(tracker.hovered?.hit == SnapZoneHit(zone: .leftEdge, display: F.mainDisplay))
        #expect(tracker.hovered?.window == moved)
        _ = tracker.handle(.dragged(to: CGPoint(x: 0, y: 0)))
        #expect(tracker.hovered?.hit.zone == .topLeftCorner)
        _ = tracker.handle(.dragged(to: middle))
        #expect(tracker.phase == .dragging)
        #expect(tracker.hovered == nil)
    }

    @Test("A read that lands with the pointer already in a zone goes straight to over")
    func readLandsInZone() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.dragged(to: leftEdge))
        _ = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones)))
        #expect(tracker.phase == .over)
    }

    @Test("Only the zones turned on when the drag began count")
    func zonesFromDragStart() {
        var tracker = trackerReadingWindow()
        let onlyTop = DropZones(layout: zones.layout, enabled: [.topEdge])
        _ = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: onlyTop)))
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.phase == .dragging)
        _ = tracker.handle(.dragged(to: CGPoint(x: 960, y: 0)))
        #expect(tracker.hovered?.hit.zone == .topEdge)
    }

    @Test("New displays mid-drag move the zones")
    func displaysChangeMidDrag() {
        var tracker = trackerDragging()
        let rightEdgeOfMain = CGPoint(x: 1919, y: 540)
        _ = tracker.handle(.dragged(to: rightEdgeOfMain))
        #expect(tracker.hovered?.hit.zone == .rightEdge)
        // A display plugged in to the right: that edge now leads onto it.
        _ = tracker.handle(.displaysRead(ScreenLayout(displays: [F.mainDisplay, F.sideDisplay])))
        #expect(tracker.phase == .dragging)
    }

    // MARK: Dropping

    @Test("Releasing in a zone snaps the window there, remembering where it was before the drag")
    func dropInZone() {
        var tracker = trackerDragging()
        _ = tracker.handle(.dragged(to: leftEdge))
        let expected = WindowSnapRequest(
            window: pressed.id, owner: F.terminal.pid, action: .leftHalf, display: F.mainDisplay.id,
            frameBeforeDrag: pressed.frame)
        #expect(tracker.handle(.released(at: leftEdge)) == .snap(expected))
        #expect(tracker.state == .dropped(expected))
    }

    @Test("Each zone snaps with its own action")
    func zoneActions() {
        let points: [(CGPoint, SnapAction)] = [
            (CGPoint(x: 1919, y: 540), .rightHalf), (CGPoint(x: 960, y: 0), .maximize),
            (CGPoint(x: 0, y: 0), .topLeft), (CGPoint(x: 1919, y: 0), .topRight),
            (CGPoint(x: 0, y: 1079), .bottomLeft), (CGPoint(x: 1919, y: 1079), .bottomRight),
        ]
        for (point, action) in points {
            var tracker = trackerDragging()
            _ = tracker.handle(.dragged(to: point))
            guard case .snap(let request) = tracker.handle(.released(at: point)) else {
                Issue.record("No snap at \(point)")
                continue
            }
            #expect(request.action == action)
        }
    }

    @Test("The release point decides, not the last drag")
    func releasePointDecides() {
        var tracker = trackerDragging()
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.handle(.released(at: middle)) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("Releasing outside every zone ends the drag with no snap")
    func dropOutside() {
        var tracker = trackerDragging()
        _ = tracker.handle(.dragged(to: middle))
        #expect(tracker.handle(.released(at: middle)) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("After a drop, moves are ignored until the next press")
    func afterDrop() {
        var tracker = trackerDragging()
        _ = tracker.handle(.dragged(to: leftEdge))
        _ = tracker.handle(.released(at: leftEdge))
        #expect(tracker.handle(.windowMoved(pressed.id)) == nil)
        #expect(tracker.handle(.dragged(to: leftEdge)) == nil)
        #expect(tracker.phase == .dropped)
        _ = tracker.handle(.pressed(at: middle, on: nil))
        #expect(tracker.phase == .pressed)
    }

    // MARK: Late answers

    @Test("A read for an earlier press is ignored")
    func staleRead() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: titleBar))
        _ = tracker.handle(.pressed(at: titleBar, on: pressed))
        _ = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones)))
        #expect(tracker.phase == .pressed)
        // The new press reads for itself.
        #expect(tracker.handle(.windowMoved(pressed.id)) == .readWindow(pressed, press: 2))
    }

    @Test("A read that arrives after the release is ignored")
    func readAfterRelease() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: leftEdge))
        _ = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones)))
        #expect(tracker.phase == .idle)
    }

    @Test("Cancelling forgets the drag, and its read")
    func cancel() {
        var tracker = trackerDragging()
        _ = tracker.handle(.dragged(to: leftEdge))
        tracker.cancel()
        #expect(tracker.phase == .idle)
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
    }
}
