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

    @Test("A resize, minimize or close reported before the read ends the press as a candidate")
    func changedBeforeRead() {
        for change in [Input.windowResized(pressed.id), .windowMinimizedOrClosed(pressed.id)] {
            var tracker = trackerReadingWindow()
            _ = tracker.handle(change)
            _ = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones)))
            _ = tracker.handle(.dragged(to: leftEdge))
            #expect(tracker.phase == .pressed)
            #expect(tracker.handle(.released(at: leftEdge)) == nil)
        }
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
        _ = tracker.handle(.windowResized(pressed.id))
        #expect(tracker.phase == .pressed)
        #expect(tracker.hovered == nil)
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
    }

    @Test("Minimizing or closing the window during the drag ends it")
    func minimizedDuringDrag() {
        var tracker = trackerDragging()
        _ = tracker.handle(.dragged(to: leftEdge))
        _ = tracker.handle(.windowMinimizedOrClosed(pressed.id))
        #expect(tracker.phase == .pressed)
        #expect(tracker.hovered == nil)
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
    }

    @Test("Another window changing during the drag doesn't matter")
    func otherWindowChanges() {
        var tracker = trackerDragging()
        _ = tracker.handle(.windowResized(WindowID(rawValue: 99)))
        _ = tracker.handle(.windowMinimizedOrClosed(WindowID(rawValue: 99)))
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

    @Test("A read for an earlier press is ignored, though that press was let go in a zone")
    func staleRead() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: leftEdge))
        _ = tracker.handle(.pressed(at: titleBar, on: pressed))
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones))) == nil)
        #expect(tracker.phase == .pressed)
        // The new press reads for itself.
        #expect(tracker.handle(.windowMoved(pressed.id)) == .readWindow(pressed, press: 2))
    }

    // MARK: Dragged away

    /// The request for the window's own size back: about the press, not the
    /// moment the read came back.
    var restoreRequest: RestoreSizeRequest {
        RestoreSizeRequest(
            press: 1, window: pressed.id, owner: F.terminal.pid, frameAtPress: pressed.frame, pressPoint: titleBar)
    }

    /// A tracker whose drag was confirmed with a size to get back.
    func trackerRestoring() -> DragSnapTracker {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones, restoresSize: true)))
        return tracker
    }

    @Test("Without a size to get back, confirming the drag asks for nothing")
    func noRestore() {
        var tracker = trackerReadingWindow()
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones))) == nil)
        #expect(tracker.phase == .dragging)
    }

    @Test("Confirmed with the pointer already far enough, the size is asked for at once, from the press")
    func restoreOnConfirmation() {
        var tracker = trackerReadingWindow()
        // The pointer is 12 points across and 4 down from the press.
        let effect = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones, restoresSize: true)))
        #expect(effect == .restoreSize(restoreRequest))
        #expect(tracker.phase == .dragging)
        // The grab is measured at the press: where the title bar was hit.
        #expect(restoreRequest.grabOffset == CGPoint(x: 300, y: 10))
    }

    @Test("The drag keeps the window as it was read, though it's getting its size back")
    func windowAsRead() {
        var tracker = trackerRestoring()
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.hovered?.window == moved)
    }

    /// The snap a release on the left edge asks for.
    var leftHalfDrop: WindowSnapRequest {
        WindowSnapRequest(
            window: pressed.id, owner: F.terminal.pid, action: .leftHalf, display: F.mainDisplay.id,
            frameBeforeDrag: pressed.frame)
    }

    @Test("Once Ruta has resized the window, its resizes are ignored for the rest of the drag")
    func resizesAfterGiven() {
        var tracker = trackerRestoring()
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: true)) == nil)
        #expect(tracker.phase == .dragging)
        // Accessibility can report Ruta's resize after the answer, or twice.
        _ = tracker.handle(.windowResized(pressed.id))
        _ = tracker.handle(.dragged(to: leftEdge))
        _ = tracker.handle(.windowResized(pressed.id))
        #expect(tracker.phase == .over)
        #expect(tracker.handle(.released(at: leftEdge)) == .snap(leftHalfDrop))
    }

    @Test("A resize while the answer is on its way, then a decline: the resize was the user's, and the drag ends")
    func resizeThenDecline() {
        var tracker = trackerRestoring()
        _ = tracker.handle(.dragged(to: leftEdge))
        _ = tracker.handle(.windowResized(pressed.id))
        // It could have been Ruta's: the drag waits for the answer.
        #expect(tracker.phase == .over)
        _ = tracker.handle(.restoreSizeFinished(press: 1, didResize: false))
        #expect(tracker.phase == .pressed)
        #expect(tracker.hovered == nil)
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
    }

    @Test("A resize while the answer is on its way, then Ruta's resize: the drag carries on")
    func resizeThenGiven() {
        var tracker = trackerRestoring()
        _ = tracker.handle(.windowResized(pressed.id))
        _ = tracker.handle(.restoreSizeFinished(press: 1, didResize: true))
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.handle(.released(at: leftEdge)) == .snap(leftHalfDrop))
    }

    @Test("Declined with no resize meanwhile: the drag carries on, and the next resize ends it")
    func declineThenResize() {
        var tracker = trackerRestoring()
        _ = tracker.handle(.restoreSizeFinished(press: 1, didResize: false))
        #expect(tracker.phase == .dragging)
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.phase == .over)
        _ = tracker.handle(.windowResized(pressed.id))
        #expect(tracker.phase == .pressed)
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
    }

    @Test("Declined, and never resized: the window drops on a zone as usual")
    func declineThenDrop() {
        var tracker = trackerRestoring()
        _ = tracker.handle(.restoreSizeFinished(press: 1, didResize: false))
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.handle(.released(at: leftEdge)) == .snap(leftHalfDrop))
    }

    @Test("An answer for an earlier press is ignored")
    func staleAnswer() {
        var tracker = trackerRestoring()
        _ = tracker.handle(.released(at: middle))
        // Pressed again on the same window, dragged away, and resized while
        // this press's own answer is on its way.
        _ = tracker.handle(.pressed(at: titleBar, on: pressed))
        _ = tracker.handle(.dragged(to: middle))
        _ = tracker.handle(.windowMoved(pressed.id))
        _ = tracker.handle(.windowRead(.init(press: 2, window: moved, zones: zones, restoresSize: true)))
        _ = tracker.handle(.windowResized(pressed.id))
        // The first press's decline says nothing about this one.
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: false)) == nil)
        #expect(tracker.phase == .dragging)
        // Its own answer does.
        _ = tracker.handle(.restoreSizeFinished(press: 2, didResize: false))
        #expect(tracker.phase == .pressed)
    }

    @Test("Without a size asked for, an answer changes nothing")
    func answerWithoutRequest() {
        var tracker = trackerPending()
        _ = tracker.handle(.restoreSizeFinished(press: 1, didResize: true))
        // Still the user's resize: nothing of Ruta's was asked for.
        _ = tracker.handle(.windowResized(pressed.id))
        #expect(tracker.phase == .pressed)
    }

    @Test("Ruta's own resize doesn't end the drag, and the drop still remembers the frame at the press")
    func dragSurvivesRestoreResize() {
        var tracker = trackerRestoring()
        #expect(tracker.handle(.windowResized(pressed.id)) == nil)
        #expect(tracker.phase == .dragging)
        _ = tracker.handle(.dragged(to: leftEdge))
        // A resize reported late, or twice, changes nothing either.
        _ = tracker.handle(.windowResized(pressed.id))
        #expect(tracker.phase == .over)

        // Let go before the answer, the drop waits for it.
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
        let expected = WindowSnapRequest(
            window: pressed.id, owner: F.terminal.pid, action: .leftHalf, display: F.mainDisplay.id,
            frameBeforeDrag: pressed.frame)
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: true)) == .snap(expected))
    }

    @Test("Minimizing or closing the window still ends a drag that's getting its size back")
    func minimizeEndsRestoringDrag() {
        var tracker = trackerRestoring()
        _ = tracker.handle(.dragged(to: leftEdge))
        _ = tracker.handle(.windowMinimizedOrClosed(pressed.id))
        #expect(tracker.phase == .pressed)
        #expect(tracker.hovered == nil)
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
    }

    @Test("A resize before the drag is confirmed is the user's, size to get back or not")
    func resizeBeforeConfirmationWithRestore() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.windowResized(pressed.id))
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones, restoresSize: true))) == nil)
        #expect(tracker.phase == .pressed)
    }

    @Test("Released outside every zone, the press ends without waiting for the answer, and asks nothing more")
    func dropOutsideAfterRestore() {
        var tracker = trackerRestoring()
        _ = tracker.handle(.dragged(to: middle))
        // The size was asked for already, and there's nothing to snap.
        #expect(tracker.handle(.released(at: middle)) == nil)
        #expect(tracker.phase == .idle)
        // The answer, when it comes, changes nothing.
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: false)) == nil)
        #expect(tracker.phase == .idle)
    }

    // MARK: Let go before the answer

    /// A tracker whose drag asked for the window's own size, then was let
    /// go on the left edge before the answer came: the release waits.
    func trackerReleasedBeforeAnswer() -> DragSnapTracker {
        var tracker = trackerRestoring()
        _ = tracker.handle(.dragged(to: leftEdge))
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
        return tracker
    }

    @Test("Let go in a zone before the answer, the release waits for it, with the preview gone")
    func releaseWaitsForAnswer() {
        let tracker = trackerReleasedBeforeAnswer()
        #expect(tracker.phase == .releasedDuringSizeRestore)
        #expect(tracker.hovered == nil)
        #expect(!tracker.isDragging)
    }

    @Test("Ruta resized the window: the waiting release snaps it to the zone")
    func waitingReleaseGiven() {
        var tracker = trackerReleasedBeforeAnswer()
        // Ruta's resize, reported before the answer, could have been
        // anyone's; the answer says it was Ruta's.
        _ = tracker.handle(.windowResized(pressed.id))
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: true)) == .snap(leftHalfDrop))
        #expect(tracker.state == .dropped(leftHalfDrop))
    }

    @Test("A resize before the release, then a decline: the resize was the user's, and nothing snaps")
    func resizeThenReleaseThenDecline() {
        var tracker = trackerRestoring()
        _ = tracker.handle(.dragged(to: leftEdge))
        _ = tracker.handle(.windowResized(pressed.id))
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
        #expect(tracker.phase == .releasedDuringSizeRestore)
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: false)) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("A resize while the release waits, then a decline: nothing snaps")
    func resizeWhileWaitingThenDecline() {
        var tracker = trackerReleasedBeforeAnswer()
        // Another window's resize says nothing about this one.
        _ = tracker.handle(.windowResized(WindowID(rawValue: 99)))
        #expect(tracker.handle(.windowResized(pressed.id)) == nil)
        #expect(tracker.phase == .releasedDuringSizeRestore)
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: false)) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("Declined with no resize: the decline had another cause, and the window snaps to the zone")
    func waitingReleaseDeclinedWithoutResize() {
        var tracker = trackerReleasedBeforeAnswer()
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: false)) == .snap(leftHalfDrop))
        #expect(tracker.state == .dropped(leftHalfDrop))
    }

    @Test("While the release waits, an answer for another press is ignored")
    func waitingReleaseIgnoresOtherPress() {
        var tracker = trackerRestoring()
        // Let go away from every zone: the first press ends, its answer still on its way.
        _ = tracker.handle(.released(at: middle))
        // Pressed again, dragged away, and let go on the left edge, then a
        // resize comes.
        _ = tracker.handle(.pressed(at: titleBar, on: pressed))
        _ = tracker.handle(.dragged(to: middle))
        _ = tracker.handle(.windowMoved(pressed.id))
        _ = tracker.handle(.windowRead(.init(press: 2, window: moved, zones: zones, restoresSize: true)))
        _ = tracker.handle(.dragged(to: leftEdge))
        _ = tracker.handle(.released(at: leftEdge))
        _ = tracker.handle(.windowResized(pressed.id))
        // The first press's resize says nothing about the one this press saw.
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: true)) == nil)
        #expect(tracker.phase == .releasedDuringSizeRestore)
        // This press's own decline does: the resize was the user's.
        #expect(tracker.handle(.restoreSizeFinished(press: 2, didResize: false)) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("Minimizing or closing the window while the release waits ends the press")
    func minimizeWhileWaiting() {
        var tracker = trackerReleasedBeforeAnswer()
        // Another window's doesn't.
        _ = tracker.handle(.windowMinimizedOrClosed(WindowID(rawValue: 99)))
        #expect(tracker.phase == .releasedDuringSizeRestore)
        _ = tracker.handle(.windowMinimizedOrClosed(pressed.id))
        #expect(tracker.phase == .idle)
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: true)) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("A new press while the release waits starts over, and the old answer is ignored")
    func newPressWhileWaiting() {
        var tracker = trackerReleasedBeforeAnswer()
        _ = tracker.handle(.pressed(at: middle, on: nil))
        #expect(tracker.phase == .pressed)
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: true)) == nil)
        #expect(tracker.phase == .pressed)
    }

    @Test("The zone found at the release stands while it waits, whatever the displays or the pointer do")
    func waitingReleaseKeepsZone() {
        var tracker = trackerRestoring()
        let rightEdgeOfMain = CGPoint(x: 1919, y: 540)
        _ = tracker.handle(.dragged(to: rightEdgeOfMain))
        _ = tracker.handle(.released(at: rightEdgeOfMain))
        // A display plugged in to the right: that edge would no longer be a
        // zone (see displaysChangeMidDrag), but the release was there.
        #expect(tracker.handle(.displaysRead(ScreenLayout(displays: [F.mainDisplay, F.sideDisplay]))) == nil)
        #expect(tracker.handle(.dragged(to: middle)) == nil)
        #expect(tracker.handle(.released(at: middle)) == nil)
        #expect(tracker.handle(.windowMoved(pressed.id)) == nil)
        #expect(tracker.phase == .releasedDuringSizeRestore)

        guard case .snap(let request) = tracker.handle(.restoreSizeFinished(press: 1, didResize: true)) else {
            Issue.record("No snap")
            return
        }
        #expect(request.action == .rightHalf)
        #expect(request.display == F.mainDisplay.id)
    }

    @Test("Cancelling forgets a release waiting for its answer")
    func cancelWaitingRelease() {
        var tracker = trackerReleasedBeforeAnswer()
        tracker.cancel()
        #expect(tracker.phase == .idle)
        #expect(tracker.handle(.restoreSizeFinished(press: 1, didResize: true)) == nil)
        #expect(tracker.phase == .idle)
    }

    // MARK: Dragged away: how far

    /// `titleBar` moved by `dx`, `dy`.
    func fromTitleBar(_ dx: CGFloat, _ dy: CGFloat) -> CGPoint {
        CGPoint(x: titleBar.x + dx, y: titleBar.y + dy)
    }

    /// A tracker whose drag was confirmed with a size to get back while the
    /// pointer was still 2 points from the press: the size is pending.
    func trackerPending() -> DragSnapTracker {
        var tracker = DragSnapTracker()
        _ = tracker.handle(.pressed(at: titleBar, on: pressed))
        _ = tracker.handle(.dragged(to: fromTitleBar(2, 0)))
        _ = tracker.handle(.windowMoved(pressed.id))
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones, restoresSize: true))) == nil)
        return tracker
    }

    @Test("A click that jitters the window keeps its size: the pointer never got far enough")
    func jitterKeepsSize() {
        var tracker = trackerPending()
        #expect(tracker.phase == .dragging)
        #expect(tracker.handle(.dragged(to: fromTitleBar(3, -3))) == nil)
        #expect(tracker.handle(.released(at: fromTitleBar(3, -3))) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("The size is asked for on the first drag that gets far enough from the press, once")
    func asksOnceFarEnough() {
        var tracker = trackerPending()
        let distance = DragSnapTracker.dragAwayDistance
        #expect(tracker.handle(.dragged(to: fromTitleBar(distance - 1, 0))) == nil)
        #expect(tracker.handle(.dragged(to: fromTitleBar(0, distance))) == .restoreSize(restoreRequest))
        #expect(tracker.handle(.dragged(to: middle)) == nil)
        #expect(tracker.phase == .dragging)
    }

    @Test("While the size is pending, a resize is the user's and ends the drag")
    func resizeWhilePending() {
        var tracker = trackerPending()
        _ = tracker.handle(.windowResized(pressed.id))
        #expect(tracker.phase == .pressed)
        #expect(tracker.handle(.dragged(to: middle)) == nil)
    }

    @Test("Dropped on a zone while the size is pending, it snaps there with no size given back")
    func dropWhilePending() {
        var tracker = DragSnapTracker()
        let nearLeftEdge = CGPoint(x: 4, y: 540)
        _ = tracker.handle(.pressed(at: nearLeftEdge, on: pressed))
        _ = tracker.handle(.dragged(to: leftEdge))
        _ = tracker.handle(.windowMoved(pressed.id))
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones, restoresSize: true))) == nil)
        #expect(tracker.phase == .over)
        guard case .snap(let request) = tracker.handle(.released(at: leftEdge)) else {
            Issue.record("No snap")
            return
        }
        #expect(request.action == .leftHalf)
    }

    @Test("Let go outside every zone, far enough away with nothing dragged there first, it still gets its size")
    func releaseFarEnough() {
        var tracker = trackerPending()
        #expect(tracker.handle(.released(at: middle)) == .restoreSize(restoreRequest))
        #expect(tracker.phase == .idle)
    }

    @Test("A flick let go less than the distance from the press keeps its size")
    func flickJitterKeepsSize() {
        var tracker = DragSnapTracker()
        _ = tracker.handle(.pressed(at: titleBar, on: pressed))
        _ = tracker.handle(.windowMoved(pressed.id))
        _ = tracker.handle(.released(at: fromTitleBar(2, 2)))
        #expect(tracker.phase == .releasedDuringRead)
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones, restoresSize: true))) == nil)
        #expect(tracker.phase == .idle)
    }

    // MARK: A quick flick

    @Test("A flick let go outside every zone gets the window its own size back")
    func flickAwayRestores() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: middle))
        let effect = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones, restoresSize: true)))
        #expect(effect == .restoreSize(restoreRequest))
        #expect(tracker.phase == .idle)
    }

    @Test("A flick let go in a zone snaps there, with no size given back first")
    func flickIntoZoneSnaps() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: leftEdge))
        let effect = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones, restoresSize: true)))
        let expected = WindowSnapRequest(
            window: pressed.id, owner: F.terminal.pid, action: .leftHalf, display: F.mainDisplay.id,
            frameBeforeDrag: pressed.frame)
        #expect(effect == .snap(expected))
        #expect(tracker.state == .dropped(expected))
    }

    @Test("A release before the read is back waits for it, then snaps where it was let go")
    func flickSnaps() {
        var tracker = trackerReadingWindow()
        #expect(tracker.handle(.released(at: leftEdge)) == nil)
        #expect(tracker.phase == .releasedDuringRead)
        #expect(tracker.hovered == nil)

        let expected = WindowSnapRequest(
            window: pressed.id, owner: F.terminal.pid, action: .leftHalf, display: F.mainDisplay.id,
            frameBeforeDrag: pressed.frame)
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones))) == .snap(expected))
        #expect(tracker.state == .dropped(expected))
    }

    @Test("The release point decides a flick, not where the pointer was when the window moved")
    func flickReleasePointDecides() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: CGPoint(x: 1919, y: 1079)))
        guard case .snap(let request) = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones)))
        else {
            Issue.record("No snap")
            return
        }
        #expect(request.action == .bottomRight)
    }

    @Test("A flick let go outside every zone ends once the read is back, with no snap")
    func flickOutside() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: middle))
        #expect(tracker.phase == .releasedDuringRead)
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones))) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("A flick goes by the zones the read found")
    func flickUsesReadZones() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: leftEdge))
        let onlyTop = DropZones(layout: zones.layout, enabled: [.topEdge])
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: onlyTop))) == nil)
        #expect(tracker.phase == .idle)
    }

    @Test("A flicked window Ruta may not snap, or one that changed size, isn't snapped")
    func flickNotADrag() {
        let resized = F.snapshot(7, at: CGRect(x: 380, y: 300, width: 720, height: 500))
        for window in [nil, resized] {
            var tracker = trackerReadingWindow()
            _ = tracker.handle(.released(at: leftEdge))
            #expect(tracker.handle(.windowRead(.init(press: 1, window: window, zones: zones))) == nil)
            #expect(tracker.phase == .idle)
        }
    }

    @Test("A flicked window resized before the read is back isn't snapped")
    func flickResizedBeforeRead() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: leftEdge))
        // Another window changing doesn't matter.
        _ = tracker.handle(.windowResized(WindowID(rawValue: 99)))
        #expect(tracker.phase == .releasedDuringRead)
        _ = tracker.handle(.windowResized(pressed.id))
        #expect(tracker.phase == .idle)
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones))) == nil)
    }

    @Test("While a flick waits for its read, moves and drags change nothing")
    func flickIgnoresMoves() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: leftEdge))
        #expect(tracker.handle(.windowMoved(pressed.id)) == nil)
        #expect(tracker.handle(.dragged(to: middle)) == nil)
        #expect(tracker.handle(.released(at: middle)) == nil)
        #expect(tracker.phase == .releasedDuringRead)
        // Still the first release point.
        guard case .snap(let request) = tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones)))
        else {
            Issue.record("No snap")
            return
        }
        #expect(request.action == .leftHalf)
    }

    @Test("Cancelling forgets a flick waiting for its read")
    func cancelFlick() {
        var tracker = trackerReadingWindow()
        _ = tracker.handle(.released(at: leftEdge))
        tracker.cancel()
        #expect(tracker.handle(.windowRead(.init(press: 1, window: moved, zones: zones))) == nil)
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
