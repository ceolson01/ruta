import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Cycle tracker")
struct CycleTrackerTests {
    let command = RutaCommand.tile(.frontmostApp)
    let a = WindowID(rawValue: 1)
    let b = WindowID(rawValue: 2)
    let left = CGRect(x: 0, y: 0, width: 500, height: 800)
    let right = CGRect(x: 508, y: 0, width: 500, height: 800)

    /// A tracker that just applied variant `variant` of 3, leaving a and b at left and right.
    func tracker(after variant: Int = 0) -> CycleTracker {
        var tracker = CycleTracker()
        tracker.commandStarted(command)
        tracker.record(command, variant: variant, of: 3, leavingWindowsAt: [a: left, b: right])
        return tracker
    }

    @Test("The first press is variant 0")
    func firstPress() {
        #expect(CycleTracker().variant(for: command, windowsAt: [a: left]) == 0)
    }

    @Test("The same command on the same windows advances, wrapping around")
    func advances() {
        #expect(tracker(after: 0).variant(for: command, windowsAt: [a: left, b: right]) == 1)
        #expect(tracker(after: 1).variant(for: command, windowsAt: [a: left, b: right]) == 2)
        #expect(tracker(after: 2).variant(for: command, windowsAt: [a: left, b: right]) == 0)
    }

    @Test("Frames within 2 points still count as where Ruta left them")
    func tolerance() {
        let nudged = left.offsetBy(dx: 2, dy: -2)
        #expect(tracker().variant(for: command, windowsAt: [a: nudged, b: right]) == 1)
    }

    @Test("A window moved more than 2 points restarts the cycle")
    func moved() {
        let moved = left.offsetBy(dx: 3, dy: 0)
        #expect(tracker().variant(for: command, windowsAt: [a: moved, b: right]) == 0)
        let resized = CGRect(x: 0, y: 0, width: 500, height: 790)
        #expect(tracker().variant(for: command, windowsAt: [a: resized, b: right]) == 0)
    }

    @Test("Different windows restart the cycle")
    func differentWindows() {
        let c = WindowID(rawValue: 3)
        #expect(tracker().variant(for: command, windowsAt: [a: left]) == 0)
        #expect(tracker().variant(for: command, windowsAt: [a: left, b: right, c: right]) == 0)
        #expect(tracker().variant(for: command, windowsAt: [a: left, c: right]) == 0)
    }

    @Test("Another command in between restarts the cycle")
    func otherCommand() {
        var tracker = tracker()
        tracker.commandStarted(.toggleMark)
        tracker.commandStarted(command)
        #expect(tracker.variant(for: command, windowsAt: [a: left, b: right]) == 0)
    }

    @Test("Starting the same command keeps the cycle")
    func sameCommand() {
        var tracker = tracker()
        tracker.commandStarted(command)
        #expect(tracker.variant(for: command, windowsAt: [a: left, b: right]) == 1)
    }

    @Test("A different command never continues another's cycle")
    func differentCommand() {
        #expect(tracker().variant(for: .tile(.allVisible), windowsAt: [a: left, b: right]) == 0)
    }

    @Test("A variant past the count is wrapped when recorded")
    func wrapsOnRecord() {
        var tracker = CycleTracker()
        tracker.record(command, variant: 4, of: 3, leavingWindowsAt: [a: left])
        #expect(tracker.variant(for: command, windowsAt: [a: left]) == 2)
    }
}

@Suite("Undo history")
struct UndoHistoryTests {
    func move(_ id: UInt32, x: CGFloat, owner: ProcessID = 1) -> WindowMove {
        WindowMove(
            window: WindowID(rawValue: id), owner: owner, before: CGRect(x: x, y: 0, width: 10, height: 10),
            after: CGRect(x: x + 100, y: 0, width: 10, height: 10))
    }

    @Test("Layouts are kept oldest first, and removed by position")
    func order() {
        var history = UndoHistory()
        history.record([move(1, x: 0)])
        history.record([move(2, x: 0), move(3, x: 0)])
        #expect(history.layouts == [[move(1, x: 0)], [move(2, x: 0), move(3, x: 0)]])
        history.remove(at: 1)
        #expect(history.layouts == [[move(1, x: 0)]])
    }

    @Test("A layout that moved nothing isn't remembered")
    func empty() {
        var history = UndoHistory()
        history.record([])
        #expect(history.layouts.isEmpty)
    }

    @Test("Moves that left their window in place aren't remembered")
    func inPlace() {
        let frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        let stayed = WindowMove(window: WindowID(rawValue: 1), owner: 1, before: frame, after: frame)
        let nudged = WindowMove(
            window: WindowID(rawValue: 2), owner: 1, before: frame, after: frame.offsetBy(dx: 2, dy: 0))
        var history = UndoHistory()
        history.record([stayed, nudged])
        #expect(history.layouts.isEmpty)

        history.record([stayed, move(3, x: 0)])
        #expect(history.layouts == [[move(3, x: 0)]])
    }

    @Test("Only the newest 20 layouts are kept")
    func capacity() {
        var history = UndoHistory()
        for index in 0..<25 {
            history.record([move(1, x: CGFloat(index))])
        }
        #expect(history.layouts.count == 20)
        #expect(history.layouts.first == [move(1, x: 5)])
        #expect(history.layouts.last == [move(1, x: 24)])
    }

    // MARK: Readiness

    /// Two windows of app 1 and one of app 2, moved by one layout.
    var layout: [WindowMove] {
        [move(1, x: 0), move(2, x: 20), move(3, x: 40, owner: 2)]
    }

    @Test("Windows still where the layout left them are ready, within 2 points")
    func ready() {
        let frames = [
            WindowID(rawValue: 1): layout[0].after.offsetBy(dx: 2, dy: 1),
            WindowID(rawValue: 2): layout[1].after,
            WindowID(rawValue: 3): layout[2].after,
        ]
        #expect(UndoHistory.readiness(of: layout, given: frames) == .ready(layout))
    }

    @Test("Windows moved since or unreadable are left out, as long as one is ready")
    func partlyReady() {
        let frames = [
            WindowID(rawValue: 1): layout[0].after.offsetBy(dx: 30, dy: 0),
            WindowID(rawValue: 3): layout[2].after,
        ]
        #expect(UndoHistory.readiness(of: layout, given: frames) == .ready([layout[2]]))
    }

    @Test("No window ready and some unreadable: names the unreadable windows' apps")
    func unreadable() {
        let frames = [WindowID(rawValue: 1): layout[0].before]
        #expect(UndoHistory.readiness(of: layout, given: frames) == .unreadable(owners: [1, 2]))
        #expect(UndoHistory.readiness(of: layout, given: [:]) == .unreadable(owners: [1, 2]))
    }

    @Test("Every window moved since: outdated")
    func outdated() {
        let frames = Dictionary(uniqueKeysWithValues: layout.map { ($0.window, $0.before) })
        #expect(UndoHistory.readiness(of: layout, given: frames) == .outdated)
    }
}

@Suite("Restore frames")
struct RestoreFramesTests {
    let id = WindowID(rawValue: 1)
    let home = CGRect(x: 100, y: 100, width: 600, height: 400)
    let leftHalf = CGRect(x: 0, y: 0, width: 960, height: 1080)
    let rightHalf = CGRect(x: 960, y: 0, width: 960, height: 1080)

    func move(from before: CGRect, to after: CGRect) -> WindowMove {
        WindowMove(window: id, owner: 1, before: before, after: after)
    }

    @Test("A window Ruta never moved has no restore frame")
    func neverMoved() {
        #expect(RestoreFrames().restoreFrame(for: id, at: home) == nil)
    }

    @Test("The restore frame is where the window was before the streak's first move")
    func streak() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: leftHalf)], sizing: .chosenByRuta)
        frames.record([move(from: leftHalf, to: rightHalf)], sizing: .chosenByRuta)
        #expect(frames.restoreFrame(for: id, at: rightHalf) == home)
    }

    @Test("A move by someone else ends the streak")
    func movedByHand() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: leftHalf)], sizing: .chosenByRuta)
        let dragged = CGRect(x: 300, y: 200, width: 960, height: 1080)
        #expect(frames.restoreFrame(for: id, at: dragged) == nil)

        frames.record([move(from: dragged, to: rightHalf)], sizing: .chosenByRuta)
        #expect(frames.restoreFrame(for: id, at: rightHalf) == dragged)
    }

    @Test("Frames within 2 points continue the streak")
    func tolerance() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: leftHalf)], sizing: .chosenByRuta)
        let nudged = leftHalf.offsetBy(dx: 1, dy: 2)
        #expect(frames.restoreFrame(for: id, at: nudged) == home)
        frames.record([move(from: nudged, to: rightHalf)], sizing: .chosenByRuta)
        #expect(frames.restoreFrame(for: id, at: rightHalf) == home)
    }

    @Test("Ending the streak forgets the restore frame")
    func endStreak() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: leftHalf)], sizing: .chosenByRuta)
        frames.endStreak(for: id)
        #expect(frames.restoreFrame(for: id, at: leftHalf) == nil)
    }

    @Test("Past the capacity, the window moved longest ago is forgotten")
    func capacity() {
        var frames = RestoreFrames()
        for raw in 1...UInt32(RestoreFrames.capacity + 1) {
            frames.record(
                [WindowMove(window: WindowID(rawValue: raw), owner: 1, before: home, after: leftHalf)],
                sizing: .chosenByRuta)
        }
        #expect(frames.restoreFrame(for: WindowID(rawValue: 1), at: leftHalf) == nil)
        #expect(frames.restoreFrame(for: WindowID(rawValue: 2), at: leftHalf) == home)
    }

    // MARK: Whose size

    /// `home` made larger by a step: Make Larger's move.
    var larger: CGRect { home.insetBy(dx: -30, dy: -30) }
    /// The left half's size, centered: Center's move.
    var centered: CGRect { CGRect(x: 480, y: 0, width: 960, height: 1080) }

    @Test("A snap or tile that fills part of the screen gives the window's own size back")
    func rutasSize() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: leftHalf)], sizing: .chosenByRuta)
        #expect(frames.sizeToRestore(for: id, at: leftHalf) == home.size)
    }

    @Test("Made larger or smaller after a snap, the size is the user's: none to give back")
    func snapThenLarger() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: leftHalf)], sizing: .chosenByRuta)
        // Pinned to the screen's left edge, it grows to the right only.
        let largerHalf = CGRect(x: 0, y: 0, width: 990, height: 1080)
        frames.record([move(from: leftHalf, to: largerHalf)], sizing: .chosenByUser)
        #expect(frames.sizeToRestore(for: id, at: largerHalf) == nil)
        // Restore still knows where the user had it.
        #expect(frames.restoreFrame(for: id, at: largerHalf) == home)
    }

    @Test("Centered after a snap, it's still a size Ruta chose")
    func snapThenCenter() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: leftHalf)], sizing: .chosenByRuta)
        frames.record([move(from: leftHalf, to: centered)], sizing: .asBefore)
        #expect(frames.sizeToRestore(for: id, at: centered) == home.size)
    }

    @Test("Made larger on its own, the size is the user's")
    func largerAlone() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: larger)], sizing: .chosenByUser)
        #expect(frames.sizeToRestore(for: id, at: larger) == nil)
        #expect(frames.restoreFrame(for: id, at: larger) == home)
    }

    @Test("A streak that starts by keeping the size isn't Ruta's size")
    func centerAlone() {
        var frames = RestoreFrames()
        let movedOver = home.offsetBy(dx: 500, dy: 0)
        frames.record([move(from: home, to: movedOver)], sizing: .asBefore)
        #expect(frames.sizeToRestore(for: id, at: movedOver) == nil)
    }

    @Test("Made larger, then snapped: the size is Ruta's again, and the one given back is from before both")
    func largerThenSnap() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: larger)], sizing: .chosenByUser)
        frames.record([move(from: larger, to: leftHalf)], sizing: .chosenByRuta)
        #expect(frames.sizeToRestore(for: id, at: leftHalf) == home.size)
    }

    @Test("Keeping the size keeps the mark, whichever it was")
    func asBeforeKeepsMark() {
        var rutas = RestoreFrames()
        rutas.record([move(from: home, to: leftHalf)], sizing: .chosenByRuta)
        rutas.record([move(from: leftHalf, to: rightHalf)], sizing: .asBefore)
        #expect(rutas.sizeToRestore(for: id, at: rightHalf) == home.size)

        var users = RestoreFrames()
        let movedOver = larger.offsetBy(dx: 500, dy: 0)
        users.record([move(from: home, to: larger)], sizing: .chosenByUser)
        users.record([move(from: larger, to: movedOver)], sizing: .asBefore)
        #expect(users.sizeToRestore(for: id, at: movedOver) == nil)
    }

    @Test("A move that can't tell whose size it leaves, as undo's, clears the mark but continues the streak")
    func unknownClearsMark() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: leftHalf)], sizing: .chosenByRuta)
        frames.record([move(from: leftHalf, to: rightHalf)], sizing: .chosenByRuta)
        // Undo puts the left half back.
        frames.record([move(from: rightHalf, to: leftHalf)], sizing: .unknown)
        #expect(frames.sizeToRestore(for: id, at: leftHalf) == nil)
        #expect(frames.restoreFrame(for: id, at: leftHalf) == home)
    }

    @Test("A new streak after a move by someone else starts from the user's own size")
    func newStreakForgetsMark() {
        var frames = RestoreFrames()
        frames.record([move(from: home, to: leftHalf)], sizing: .chosenByRuta)
        let dragged = leftHalf.offsetBy(dx: 300, dy: 0)
        frames.record([move(from: dragged, to: centered)], sizing: .asBefore)
        #expect(frames.sizeToRestore(for: id, at: centered) == nil)
    }

    @Test("No size to give back when it's the size the window has, or it isn't where the streak left it")
    func noSizeToGiveBack() {
        var frames = RestoreFrames()
        let sameSize = CGRect(origin: .zero, size: CGSize(width: home.width + 2, height: home.height))
        frames.record([move(from: home, to: sameSize)], sizing: .chosenByRuta)
        #expect(frames.sizeToRestore(for: id, at: sameSize) == nil)

        frames.record([move(from: sameSize, to: leftHalf)], sizing: .chosenByRuta)
        #expect(frames.sizeToRestore(for: id, at: leftHalf.offsetBy(dx: 40, dy: 0)) == nil)
    }
}

@Suite("Move sizing")
struct MoveSizingTests {
    @Test("Actions that fill a set part of the screen choose the size; Larger and Smaller are the user's")
    func actions() {
        for action in SnapAction.allCases {
            let expected: MoveSizing =
                switch action {
                case .leftHalf, .rightHalf, .topHalf, .bottomHalf, .topLeft, .topRight, .bottomLeft, .bottomRight,
                    .firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds, .maximize:
                    .chosenByRuta
                case .larger, .smaller: .chosenByUser
                case .center, .nextDisplay, .previousDisplay: .asBefore
                }
            #expect(MoveSizing(action) == expected, "\(action)")
        }
    }

    @Test("Each kind decides the mark, or keeps the one before; a size no one can vouch for is the user's")
    func marks() {
        for wasRutas in [false, true] {
            #expect(MoveSizing.chosenByRuta.leavesRutasSize(after: wasRutas))
            #expect(!MoveSizing.chosenByUser.leavesRutasSize(after: wasRutas))
            #expect(MoveSizing.asBefore.leavesRutasSize(after: wasRutas) == wasRutas)
            #expect(!MoveSizing.unknown.leavesRutasSize(after: wasRutas))
        }
    }
}
