import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Dispatcher: giving a dragged window its size back", .timeLimit(.minutes(1)))
struct DispatcherRestoreSizeTests {
    typealias F = Fixtures

    let first = WindowID(rawValue: 1)
    let second = WindowID(rawValue: 2)

    /// Two Terminal windows; window 1 is focused.
    func harness() async -> DispatcherHarness {
        await DispatcherHarness(FakeDesktop(windows: F.cascade(2)))
    }

    /// A point on `frame`'s title bar, a quarter of the way along.
    func titleBar(of frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + frame.width / 4, y: frame.minY + 10)
    }

    /// The request drag-to-snap makes when window `id`, at `frame`, is
    /// pressed on its title bar, by press `press` (the first unless a test
    /// says otherwise).
    func request(_ id: UInt32, at frame: CGRect, press: Int = 1) -> RestoreSizeRequest {
        RestoreSizeRequest(
            press: press, window: WindowID(rawValue: id), owner: F.terminal.pid, frameAtPress: frame,
            pressPoint: titleBar(of: frame))
    }

    /// Asks the dispatcher to give window `id`, pressed at `frame`, its own
    /// size back, as drag-to-snap does while that press is still the
    /// latest, and returns its answer.
    func restoreSize(
        _ id: UInt32, at frame: CGRect, press: Int = 1, in harness: DispatcherHarness
    ) async -> RestoreSizeOutcome {
        await harness.restoreSize(request(id, at: frame, press: press))
    }

    /// Snaps window 1 to the left half, and returns where it was before and
    /// where the snap left it.
    func snapLeft(_ harness: DispatcherHarness) async throws -> (original: CGRect, snapped: CGRect) {
        let original = try #require(harness.desktop.frame(of: 1))
        _ = try await harness.applied(.snap(.leftHalf))
        return (original, try #require(harness.desktop.frame(of: 1)))
    }

    /// Asks the dispatcher to give window `id`, pressed at `frame`, its own
    /// size back, and returns the window's size afterwards, or nil when the
    /// dispatcher said it left the window alone.
    func sizeAfterDraggingAway(_ id: UInt32, at frame: CGRect, in harness: DispatcherHarness) async -> CGSize? {
        guard await restoreSize(id, at: frame, in: harness) == .resized else { return nil }
        return harness.desktop.frame(of: id)?.size
    }

    /// How many times a plan has been applied so far.
    func applyCount(_ harness: DispatcherHarness) -> Int {
        harness.desktop.calls.count(where: { if case .applyStarted = $0 { true } else { false } })
    }

    // MARK: Asking

    @Test("A window Ruta snapped has the size it had before the snap to get back")
    func sizeAfterSnap() async throws {
        let harness = await harness()
        let (original, snapped) = try await snapLeft(harness)
        #expect(harness.dispatcher.shouldRestoreSize(for: first, at: snapped))
        #expect(await sizeAfterDraggingAway(1, at: snapped, in: harness) == original.size)
    }

    @Test("A window Ruta never moved, or that was moved since, has no size to get back")
    func noStreak() async throws {
        let harness = await harness()
        let untouched = try #require(harness.desktop.frame(of: 2))
        #expect(!harness.dispatcher.shouldRestoreSize(for: second, at: untouched))

        let (_, snapped) = try await snapLeft(harness)
        // Pressed somewhere else than where Ruta left it: moved by hand since.
        #expect(!harness.dispatcher.shouldRestoreSize(for: first, at: snapped.offsetBy(dx: 40, dy: 0)))
    }

    @Test("A window Ruta moved without resizing it has no size to get back")
    func onlyMoved() async throws {
        let harness = await harness()
        _ = try await harness.applied(.snap(.center))
        let centered = try #require(harness.desktop.frame(of: 1))
        #expect(!harness.dispatcher.shouldRestoreSize(for: first, at: centered))
    }

    @Test("Made larger or smaller after a snap, the size is the user's: none to get back")
    func snapThenResize() async throws {
        for step in [SnapAction.larger, .smaller] {
            let harness = await harness()
            _ = try await snapLeft(harness)
            _ = try await harness.applied(.snap(step))
            let resized = try #require(harness.desktop.frame(of: 1))
            #expect(!harness.dispatcher.shouldRestoreSize(for: first, at: resized), "\(step)")
        }
    }

    @Test("Centered after a snap, it's still a size Ruta chose")
    func snapThenCenter() async throws {
        let harness = await harness()
        let (original, _) = try await snapLeft(harness)
        _ = try await harness.applied(.snap(.center))
        let centered = try #require(harness.desktop.frame(of: 1))
        #expect(harness.dispatcher.shouldRestoreSize(for: first, at: centered))
        #expect(await sizeAfterDraggingAway(1, at: centered, in: harness) == original.size)
    }

    @Test("Made larger on its own, the size is the user's")
    func largerAlone() async throws {
        let harness = await harness()
        _ = try await harness.applied(.snap(.larger))
        let larger = try #require(harness.desktop.frame(of: 1))
        #expect(!harness.dispatcher.shouldRestoreSize(for: first, at: larger))
    }

    @Test("Made larger, then snapped: the size from before both comes back")
    func largerThenSnap() async throws {
        let harness = await harness()
        let original = try #require(harness.desktop.frame(of: 1))
        _ = try await harness.applied(.snap(.larger))
        _ = try await harness.applied(.snap(.leftHalf))
        let snapped = try #require(harness.desktop.frame(of: 1))
        #expect(harness.dispatcher.shouldRestoreSize(for: first, at: snapped))
        #expect(await sizeAfterDraggingAway(1, at: snapped, in: harness) == original.size)
    }

    @Test("Made larger, snapped, then undone: back at the user's larger size, which it keeps")
    func largerThenSnapThenUndo() async throws {
        let harness = await harness()
        _ = try await harness.applied(.snap(.larger))
        let larger = try #require(harness.desktop.frame(of: 1))
        _ = try await harness.applied(.snap(.leftHalf))
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 1) == larger)

        #expect(!harness.dispatcher.shouldRestoreSize(for: first, at: larger))
        #expect(await restoreSize(1, at: larger, in: harness) == .declined)
        #expect(harness.desktop.frame(of: 1) == larger)
    }

    @Test("Snapped twice, then undone: no size to get back, though Ruta chose it, since Undo can't tell")
    func snapThenSnapThenUndo() async throws {
        let harness = await harness()
        let (original, snapped) = try await snapLeft(harness)
        _ = try await harness.applied(.snap(.rightHalf))
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 1) == snapped)
        // The trade-off for never taking away a size the user chose: the
        // left half is Ruta's, but after Undo it's kept like the user's.
        #expect(!harness.dispatcher.shouldRestoreSize(for: first, at: snapped))
        #expect(await restoreSize(1, at: snapped, in: harness) == .declined)
        #expect(harness.desktop.frame(of: 1) == snapped)
        // Restore still knows the way home: Undo continued the streak.
        _ = try await harness.applied(.restore)
        #expect(harness.desktop.frame(of: 1) == original)
    }

    @Test("Turned off in Settings, no window has a size to get back")
    func turnedOff() async throws {
        let harness = await harness()
        let (_, snapped) = try await snapLeft(harness)
        harness.configuration.update { $0.snap.snapAreas.restoresSizeWhenDraggedAway = false }
        #expect(!harness.dispatcher.shouldRestoreSize(for: first, at: snapped))
    }

    // MARK: Restoring

    @Test("The window gets its own size back, with the grabbed point still under the pointer")
    func restoresAroundGrabPoint() async throws {
        let harness = await harness()
        let (original, snapped) = try await snapLeft(harness)
        let press = titleBar(of: snapped)

        // By the time the request runs, the drag has carried the window and
        // the pointer on.
        let dragged = snapped.offsetBy(dx: 150, dy: 60)
        harness.desktop.move(1, to: dragged)
        let pointer = CGPoint(x: press.x + 150, y: press.y + 60)
        #expect(await restoreSize(1, at: snapped, in: harness) == .resized)

        let frame = try #require(harness.desktop.frame(of: 1))
        #expect(frame.size == original.size)
        // Still a quarter of the way along the title bar, and as far below
        // the top as at the press.
        #expect(abs(frame.minX + frame.width / 4 - pointer.x) <= 0.5)
        #expect(frame.minY == pointer.y - 10)
        #expect(
            frame
                == DragAwayResize.frame(
                    resizing: dragged, to: original.size, grabbedAt: CGPoint(x: snapped.width / 4, y: 10)))
    }

    @Test("Tiled windows get their own size back too")
    func tiled() async throws {
        let harness = await harness()
        let original = try #require(harness.desktop.frame(of: 2))
        _ = try await harness.applied(.tile(.frontmostApp))
        let tiled = try #require(harness.desktop.frame(of: 2))
        #expect(harness.dispatcher.shouldRestoreSize(for: second, at: tiled))

        #expect(await sizeAfterDraggingAway(2, at: tiled, in: harness) == original.size)
    }

    @Test("A window dropped on a zone gets its own size back when it's dragged off again")
    func dropped() async throws {
        let harness = await harness()
        let original = try #require(harness.desktop.frame(of: 2))
        harness.desktop.move(2, to: CGRect(x: -300, y: 400, width: original.width, height: original.height))
        _ = try await harness.drop(
            WindowSnapRequest(
                window: second, owner: F.terminal.pid, action: .leftHalf, display: F.mainDisplay.id,
                frameBeforeDrag: original))
        let dropped = try #require(harness.desktop.frame(of: 2))

        #expect(await sizeAfterDraggingAway(2, at: dropped, in: harness) == original.size)
    }

    // MARK: Not remembered

    @Test("It isn't remembered: let go away from every zone, Undo and Restore find nothing of it")
    func notRemembered() async throws {
        let harness = await harness()
        let (_, snapped) = try await snapLeft(harness)
        harness.desktop.move(1, to: snapped.offsetBy(dx: 150, dy: 60))
        #expect(await restoreSize(1, at: snapped, in: harness) == .resized)

        // Had the resize been remembered, Restore would undo it, and Undo
        // would find the window right where the resize left it.
        #expect(try await harness.run(.restore) == .nothingToDo(.noRestoreFrame))
        #expect(try await harness.run(.undoLayout) == .nothingToDo(.windowsMovedOrClosed))
    }

    @Test("Dropped on a zone afterwards, Restore still returns the window to the user's own frame")
    func dropThenRestore() async throws {
        let harness = await harness()
        let (original, snapped) = try await snapLeft(harness)
        harness.desktop.move(1, to: snapped.offsetBy(dx: 150, dy: 60))
        #expect(await restoreSize(1, at: snapped, in: harness) == .resized)

        // Dragged on to the right edge and dropped there. Drag-to-snap
        // remembers the frame at the press, where the snap left it.
        let restored = try #require(harness.desktop.frame(of: 1))
        harness.desktop.move(1, to: restored.offsetBy(dx: 1000, dy: 0))
        _ = try await harness.drop(
            WindowSnapRequest(
                window: first, owner: F.terminal.pid, action: .rightHalf, display: F.mainDisplay.id,
                frameBeforeDrag: snapped))

        _ = try await harness.applied(.restore)
        #expect(harness.desktop.frame(of: 1) == original)
    }

    @Test("The next press of the snap's hotkey starts the cycle over")
    func freshCycle() async throws {
        let harness = await harness()
        let (_, snapped) = try await snapLeft(harness)
        #expect(await restoreSize(1, at: snapped, in: harness) == .resized)
        // The resize publishes no result, so the next one is this press's.
        // The window is no longer where the half left it, so it's ½ again,
        // not ⅔.
        #expect(try await harness.applied(.snap(.leftHalf)).variant == 0)
    }

    // MARK: Checked again when it runs

    @Test("A hotkey that moved the window before the request ran wins")
    func hotkeyFirst() async throws {
        let harness = await harness()
        let (_, snapped) = try await snapLeft(harness)
        // The user pressed a hotkey just as the drag began, so it's queued
        // first and runs first.
        harness.dispatcher.submit(.snap(.rightHalf))
        let applies = applyCount(harness)
        #expect(await restoreSize(1, at: snapped, in: harness) == .declined)
        _ = try await harness.nextResult()
        let right = try #require(harness.desktop.frame(of: 1))
        // The hotkey's snap was the only move.
        #expect(applyCount(harness) == applies + 1)
        #expect(right.minX > snapped.minX)
    }

    @Test("A window being resized by an edge, not dragged, is left at the user's size")
    func beingResized() async throws {
        let harness = await harness()
        let (_, snapped) = try await snapLeft(harness)
        // The user is pulling the right edge in. The app reported it late,
        // so drag-to-snap took it for a drag.
        let resizing = CGRect(x: snapped.minX, y: snapped.minY, width: snapped.width - 200, height: snapped.height)
        harness.desktop.move(1, to: resizing)
        let applies = applyCount(harness)
        #expect(await restoreSize(1, at: snapped, in: harness) == .beingResized)
        #expect(harness.desktop.frame(of: 1) == resizing)
        #expect(applyCount(harness) == applies)
    }

    @Test("A point of resize since the press is the user's: the same question drag-to-snap asks")
    func resizedByAPoint() async throws {
        let harness = await harness()
        let (_, snapped) = try await snapLeft(harness)
        // Within the 2 points that still count as where Ruta left it, but two
        // reports of one window moments apart only differ by rounding.
        let resizing = CGRect(x: snapped.minX, y: snapped.minY, width: snapped.width - 1, height: snapped.height)
        harness.desktop.move(1, to: resizing)
        let applies = applyCount(harness)
        #expect(await restoreSize(1, at: snapped, in: harness) == .beingResized)
        #expect(harness.desktop.frame(of: 1) == resizing)
        #expect(applyCount(harness) == applies)
    }

    @Test("A window that closed before the request ran is left alone")
    func windowGone() async throws {
        let harness = await harness()
        let (_, snapped) = try await snapLeft(harness)
        harness.desktop.close(1)
        let applies = applyCount(harness)
        #expect(await restoreSize(1, at: snapped, in: harness) == .declined)
        #expect(applyCount(harness) == applies)
    }

    @Test("An ignored app's window is left alone")
    func ignoredApp() async throws {
        let harness = await harness()
        let (_, snapped) = try await snapLeft(harness)
        harness.configuration.update { $0.ignoredBundleIDs = [F.terminal.bundleID ?? ""] }
        #expect(await restoreSize(1, at: snapped, in: harness) == .declined)
        #expect(harness.desktop.frame(of: 1) == snapped)
    }

    // MARK: Only for the drag that asked

    @Test("While its press is the latest, the request asks about it once, just before resizing")
    func asksAboutItsPress() async throws {
        let harness = await harness()
        let (original, snapped) = try await snapLeft(harness)
        let asked = PressQuestions(answeringYes: 1)
        #expect(await harness.restoreSize(request(1, at: snapped), isLatestPress: asked.isLatest) == .resized)
        #expect(asked.presses == [1])
        #expect(harness.desktop.frame(of: 1)?.size == original.size)
    }

    @Test("Held up until the user pressed again, the request leaves the window's size be")
    func pressedAgainFirst() async throws {
        let harness = await harness()
        let (_, snapped) = try await snapLeft(harness)
        let applies = applyCount(harness)
        let asked = PressQuestions(answeringYes: 0)
        #expect(await harness.restoreSize(request(1, at: snapped), isLatestPress: asked.isLatest) == .declined)
        #expect(asked.presses == [1])
        #expect(harness.desktop.frame(of: 1) == snapped)
        #expect(applyCount(harness) == applies)
    }

    @Test("Held up until the user pressed again, a window being resized is still found out, and its drop skipped")
    func pressedAgainWhileBeingResized() async throws {
        let harness = await harness()
        let (snapped, resizing) = try await snapThenResize(harness)
        // The user let go on a zone, so the drop is queued, then clicked
        // somewhere before the request had its turn.
        let asked = PressQuestions(answeringYes: 0)
        #expect(await harness.restoreSize(request(1, at: snapped), isLatestPress: asked.isLatest) == .beingResized)
        // Found out from the read, before the question even came up.
        #expect(asked.presses.isEmpty)

        let result = try await harness.drop(rightEdgeDrop(press: 1, pressedAt: snapped))
        #expect(result.outcome == .nothingToDo(.windowBeingResized))
        #expect(harness.desktop.frame(of: 1) == resizing)
    }

    // MARK: A drop that was a resize

    /// The drop drag-to-snap asks for when press `press` lets window 1,
    /// pressed at `frame`, go on the right edge.
    func rightEdgeDrop(press: Int?, pressedAt frame: CGRect) -> WindowSnapRequest {
        WindowSnapRequest(
            window: first, owner: F.terminal.pid, action: .rightHalf, display: F.mainDisplay.id, frameBeforeDrag: frame,
            press: press)
    }

    /// Snaps window 1 to the left half, then has the user pull its right
    /// edge in, so a request for press 1 finds it being resized. Returns
    /// where the snap left it and the size the user is pulling it to.
    func snapThenResize(_ harness: DispatcherHarness) async throws -> (snapped: CGRect, resizing: CGRect) {
        let (_, snapped) = try await snapLeft(harness)
        let resizing = CGRect(x: snapped.minX, y: snapped.minY, width: snapped.width - 200, height: snapped.height)
        harness.desktop.move(1, to: resizing)
        return (snapped, resizing)
    }

    @Test("A drop whose press was found being resized leaves the window as the user left it, without a sound")
    func dropOfPressBeingResized() async throws {
        let harness = await harness()
        let (snapped, resizing) = try await snapThenResize(harness)
        #expect(await restoreSize(1, at: snapped, in: harness) == .beingResized)

        let applies = applyCount(harness)
        let result = try await harness.drop(rightEdgeDrop(press: 1, pressedAt: snapped))
        #expect(result == CommandResult(command: .snap(.rightHalf), outcome: .nothingToDo(.windowBeingResized)))
        #expect(result.outcome.feedback == .silent)
        #expect(harness.desktop.frame(of: 1) == resizing)
        #expect(applyCount(harness) == applies)
    }

    @Test("A skipped drop leaves another hotkey's cycle alone, and is still reported as the last result")
    func skippedDropKeepsCycle() async throws {
        let harness = await harness()
        // Window 2 snapped to the right half, then window 1 focused and
        // snapped to the left: ½, the cycle's first size.
        harness.desktop.focus(2)
        _ = try await harness.applied(.snap(.rightHalf))
        let snappedRight = try #require(harness.desktop.frame(of: 2))
        harness.desktop.focus(1)
        let firstLeft = try await harness.applied(.snap(.leftHalf))
        #expect(firstLeft.variant == 0)

        // The user pulls window 2's left edge across, in an app that reports
        // the move first, and lets go in the bottom-left corner. Its size
        // request finds it being resized, so the drop is skipped.
        harness.desktop.move(
            2, to: CGRect(x: 0, y: snappedRight.minY, width: snappedRight.maxX, height: snappedRight.height))
        #expect(await restoreSize(2, at: snappedRight, in: harness) == .beingResized)
        let skipped = try await harness.drop(
            WindowSnapRequest(
                window: second, owner: F.terminal.pid, action: .bottomLeft, display: F.mainDisplay.id,
                frameBeforeDrag: snappedRight, press: 1))
        #expect(skipped == CommandResult(command: .snap(.bottomLeft), outcome: .nothingToDo(.windowBeingResized)))
        // Reported all the same, for the log and the debug dump.
        #expect(harness.dispatcher.lastResult == skipped)
        #expect(harness.dispatcher.lastAppliedResult?.outcome == .applied(firstLeft))

        // The user never asked for that snap, so Ctrl+Opt+Left again on
        // window 1 goes on to ⅔.
        #expect(try await harness.applied(.snap(.leftHalf)).variant == 1)
    }

    @Test("Only that press's drop is skipped: a later press's drop, or a snap that's not a drag, still snaps")
    func otherDropsUnaffected() async throws {
        let harness = await harness()
        let (snapped, resizing) = try await snapThenResize(harness)
        #expect(await restoreSize(1, at: snapped, in: harness) == .beingResized)

        // The next press drags the window by its title bar to the right
        // edge, with no size to get back: its drop snaps.
        guard case .applied = try await harness.drop(rightEdgeDrop(press: 2, pressedAt: resizing)).outcome else {
            Issue.record("The next press's drop didn't snap")
            return
        }
        // A snap request with no press is no drag at all.
        guard case .applied = try await harness.drop(rightEdgeDrop(press: nil, pressedAt: resizing)).outcome else {
            Issue.record("A snap with no press didn't snap")
            return
        }
    }

    @Test("Declined for another reason, a hotkey that resized the window first: the drop still snaps")
    func otherDeclineStillDrops() async throws {
        let harness = await harness()
        let (_, snapped) = try await snapLeft(harness)
        // The user pressed Ctrl+Opt+Return just as the drag began. It runs
        // first, and makes the window another size than at the press, but
        // the request checks the streak first: the window is no longer
        // where Ruta left it at the press, so it declines for that.
        harness.dispatcher.submit(.snap(.maximize))
        #expect(await restoreSize(1, at: snapped, in: harness) == .declined)
        _ = try await harness.nextResult()

        let result = try await harness.drop(rightEdgeDrop(press: 1, pressedAt: snapped))
        guard case .applied = result.outcome else {
            Issue.record("Expected the drop to snap, got \(result.outcome)")
            return
        }
        let rightHalf = SnapPlanner(gaps: GapOptions(), options: SnapOptions())
            .frame(for: .rightHalf, variant: 0, window: snapped, on: F.mainDisplay)
        #expect(harness.desktop.frame(of: 1) == rightHalf)
    }

    @Test("Only the latest press found being resized is remembered, so the memory never grows")
    func remembersLatestPressOnly() async throws {
        let harness = await harness()
        let (snapped, _) = try await snapThenResize(harness)
        // Two presses in a row found the window being resized, the first let
        // go away from every zone, so it has no drop.
        #expect(await restoreSize(1, at: snapped, press: 1, in: harness) == .beingResized)
        #expect(await restoreSize(1, at: snapped, press: 2, in: harness) == .beingResized)

        // Drag-to-snap never queues a press's drop after a later press's
        // request, so an earlier press's verdict can't matter by now, and is
        // forgotten: had press 1 a drop this late, it would snap.
        let late = try await harness.drop(rightEdgeDrop(press: 1, pressedAt: snapped))
        guard case .applied = late.outcome else {
            Issue.record("Expected press 1 to be forgotten, got \(late.outcome)")
            return
        }
        // The latest press's is remembered.
        let latest = try await harness.drop(rightEdgeDrop(press: 2, pressedAt: snapped))
        #expect(latest.outcome == .nothingToDo(.windowBeingResized))
    }
}

extension DispatcherHarness {
    /// Asks the dispatcher to give the window `request` names its own size
    /// back, and returns its answer, once the request has run.
    ///
    /// - Parameter isLatestPress: Drag-to-snap's answer to whether the
    ///   request's press is still the latest; yes unless a test says
    ///   otherwise.
    func restoreSize(
        _ request: RestoreSizeRequest, isLatestPress: @escaping @MainActor @Sendable (Int) -> Bool = { _ in true }
    ) async -> RestoreSizeOutcome {
        // The dispatcher answers through a closure; a continuation turns
        // that into a value to await.
        await withCheckedContinuation { reply in
            dispatcher.restoreSize(request, isLatestPress: isLatestPress) { reply.resume(returning: $0) }
        }
    }
}

/// Answers the dispatcher's "is this press still the latest?", and notes
/// each press it was asked about.
final class PressQuestions {
    /// The presses asked about, in order.
    private(set) var presses: [Int] = []
    /// How many more times to answer yes; no after that, as if the user
    /// pressed again just then.
    private var yesesLeft: Int

    init(answeringYes yeses: Int) {
        yesesLeft = yeses
    }

    func isLatest(_ press: Int) -> Bool {
        presses.append(press)
        defer { yesesLeft -= 1 }
        return yesesLeft > 0
    }
}
