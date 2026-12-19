import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Dispatcher: undo and restore", .timeLimit(.minutes(1)))
struct DispatcherHistoryTests {
    typealias F = Fixtures

    func frame(_ id: UInt32) -> CGRect {
        F.cascadeFrame(id, on: F.mainDisplay)
    }

    /// A place no layout puts a window, as if the user dragged it there.
    let dragged = CGRect(x: 400, y: 300, width: 800, height: 600)

    /// Two Terminal windows (1 focused, 2) and one Notes window (9).
    func terminalAndNotes() async -> DispatcherHarness {
        await DispatcherHarness(FakeDesktop(windows: F.cascade(2) + F.cascade(1, of: F.notes, from: 9)))
    }

    // MARK: Undo

    @Test("Undo puts every window back, skipping windows that closed")
    func undoTile() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(4)))
        _ = try await harness.applied(.tile(.frontmostApp))
        harness.desktop.close(2)

        let undone = try await harness.applied(.undoLayout)
        #expect(Set(undone.plan.windowIDs.map(\.rawValue)) == [1, 3, 4])
        for id: UInt32 in [1, 3, 4] {
            #expect(harness.desktop.frame(of: id) == frame(id))
        }
    }

    @Test("Undo steps back one layout at a time")
    func stepsBack() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.leftHalf))
        let left = try #require(harness.desktop.frame(of: 1))
        _ = try await harness.applied(.snap(.rightHalf))

        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 1) == left)
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 1) == frame(1))
        #expect(try await harness.run(.undoLayout) == .nothingToDo(.nothingToUndo))
    }

    @Test("A layout that moved nothing isn't remembered, so one undo goes back")
    func noOpLayout() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.maximize))
        // Already maximized: this press moves nothing.
        _ = try await harness.applied(.snap(.maximize))

        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 1) == frame(1))
        #expect(try await harness.run(.undoLayout) == .nothingToDo(.nothingToUndo))
    }

    @Test("Undo leaves a window moved since where it is")
    func movedSince() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(2)))
        _ = try await harness.applied(.tile(.frontmostApp))
        harness.desktop.move(1, to: dragged)

        let undone = try await harness.applied(.undoLayout)
        #expect(undone.plan.windowIDs.map(\.rawValue) == [2])
        #expect(harness.desktop.frame(of: 1) == dragged)
        #expect(harness.desktop.frame(of: 2) == frame(2))
    }

    @Test("A layout whose windows all moved since is forgotten")
    func allMovedSince() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.leftHalf))
        harness.desktop.move(1, to: dragged)

        #expect(try await harness.run(.undoLayout) == .nothingToDo(.windowsMovedOrClosed))
        #expect(harness.desktop.frame(of: 1) == dragged)
        #expect(try await harness.run(.undoLayout) == .nothingToDo(.nothingToUndo))
    }

    @Test("Undo passes over a layout whose windows moved since to the one before")
    func skipsOutdated() async throws {
        let harness = await terminalAndNotes()
        harness.desktop.focus(9)
        _ = try await harness.applied(.snap(.leftHalf))
        harness.desktop.focus(1)
        _ = try await harness.applied(.snap(.rightHalf))
        harness.desktop.move(1, to: dragged)

        let undone = try await harness.applied(.undoLayout)
        #expect(undone.plan.windowIDs.map(\.rawValue) == [9])
        #expect(harness.desktop.frame(of: 9) == frame(9))
        #expect(harness.desktop.frame(of: 1) == dragged)
    }

    @Test("Windows on another Space: the layout waits, and undo works once they're back")
    func otherSpace() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(2)))
        _ = try await harness.applied(.tile(.frontmostApp))
        let tiled = try [1, 2].map { try #require(harness.desktop.frame(of: $0)) }
        harness.desktop.moveToOtherSpace(1)
        harness.desktop.moveToOtherSpace(2)

        #expect(try await harness.run(.undoLayout) == .nothingToDo(.windowsUnavailable))
        #expect(try [1, 2].map { try #require(harness.desktop.frame(of: $0)) } == tiled)

        harness.desktop.returnFromOtherSpace(1)
        harness.desktop.returnFromOtherSpace(2)
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 1) == frame(1))
        #expect(harness.desktop.frame(of: 2) == frame(2))
    }

    @Test("A waiting layout doesn't block undoing the ones before it")
    func waitingLayoutSkipped() async throws {
        let harness = await terminalAndNotes()
        harness.desktop.focus(9)
        _ = try await harness.applied(.snap(.leftHalf))
        harness.desktop.focus(1)
        _ = try await harness.applied(.tile(.frontmostApp))
        harness.desktop.moveToOtherSpace(1)
        harness.desktop.moveToOtherSpace(2)

        let older = try await harness.applied(.undoLayout)
        #expect(older.plan.windowIDs.map(\.rawValue) == [9])
        #expect(harness.desktop.frame(of: 9) == frame(9))

        harness.desktop.returnFromOtherSpace(1)
        harness.desktop.returnFromOtherSpace(2)
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 1) == frame(1))
    }

    @Test("Windows closed while their app runs: the layout waits, since they can't be told apart from hidden ones")
    func closedAppRunning() async throws {
        let harness = await terminalAndNotes()
        _ = try await harness.applied(.tile(.frontmostApp))
        harness.desktop.close(1)
        harness.desktop.close(2)
        #expect(try await harness.run(.undoLayout) == .nothingToDo(.windowsUnavailable))
        #expect(try await harness.run(.undoLayout) == .nothingToDo(.windowsUnavailable))
    }

    @Test("Windows closed along with their app: the layout is forgotten")
    func closedAppQuit() async throws {
        let harness = await terminalAndNotes()
        harness.desktop.focus(9)
        _ = try await harness.applied(.snap(.leftHalf))
        harness.desktop.focus(1)
        _ = try await harness.applied(.tile(.frontmostApp))
        harness.desktop.quit(F.terminal)

        let undone = try await harness.applied(.undoLayout)
        #expect(undone.plan.windowIDs.map(\.rawValue) == [9])
        #expect(try await harness.run(.undoLayout) == .nothingToDo(.nothingToUndo))
    }

    @Test("Undo without access keeps the layout for later")
    func undoWithoutAccess() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.leftHalf))
        harness.desktop.setAccess(.none)
        #expect(try await harness.run(.undoLayout) == .needsAccessibility)
        harness.desktop.setAccess(.allApps)
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 1) == frame(1))
    }

    @Test("Undo reads only the apps whose windows it moves back")
    func undoReadsOwners() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1) + F.cascade(1, of: F.notes, from: 5)))
        _ = try await harness.applied(.snap(.leftHalf))
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.calls.contains(.eligibleWindows([F.terminal.pid])))
        #expect(!harness.desktop.calls.contains(.eligibleWindows(nil)))
    }

    // MARK: Restore

    @Test("Restore returns the window to where it was before Ruta's first move")
    func restore() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.leftHalf))
        _ = try await harness.applied(.snap(.topHalf))
        _ = try await harness.applied(.restore)
        #expect(harness.desktop.frame(of: 1) == frame(1))
    }

    @Test("Restore ends the streak")
    func restoreEndsStreak() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.leftHalf))
        _ = try await harness.applied(.restore)
        #expect(try await harness.run(.restore) == .nothingToDo(.noRestoreFrame))
    }

    @Test("A restore that fails keeps the streak, so the next one still works")
    func failedRestore() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.leftHalf))
        harness.desktop.makeUnmovable(1)
        let failed = try await harness.applied(.restore)
        #expect(failed.failures == [WindowID(rawValue: 1): .notMovable])

        harness.desktop.makeMovable(1)
        _ = try await harness.applied(.restore)
        #expect(harness.desktop.frame(of: 1) == frame(1))
    }

    @Test("A move by hand ends the streak; the next snap starts a new one from there")
    func movedByHand() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.leftHalf))
        harness.desktop.move(1, to: dragged)
        #expect(try await harness.run(.restore) == .nothingToDo(.noRestoreFrame))

        _ = try await harness.applied(.snap(.rightHalf))
        _ = try await harness.applied(.restore)
        #expect(harness.desktop.frame(of: 1) == dragged)
    }

    @Test("Restore after a tile puts the focused window back")
    func restoreAfterTile() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(3)))
        _ = try await harness.applied(.tile(.frontmostApp))
        _ = try await harness.applied(.restore)
        #expect(harness.desktop.frame(of: 1) == frame(1))
        #expect(harness.desktop.frame(of: 2) != frame(2))
    }

    @Test("Restore can be undone")
    func undoRestore() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.leftHalf))
        let left = try #require(harness.desktop.frame(of: 1))
        _ = try await harness.applied(.restore)
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 1) == left)
    }
}
