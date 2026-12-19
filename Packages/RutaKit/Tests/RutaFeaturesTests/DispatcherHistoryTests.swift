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

    @Test("Undo when every window closed has nothing to do, and forgets that layout")
    func allClosed() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(2) + F.cascade(1, of: F.notes, from: 9)))
        harness.desktop.focus(9)
        _ = try await harness.applied(.snap(.leftHalf))
        harness.desktop.focus(1)
        _ = try await harness.applied(.tile(.frontmostApp))
        harness.desktop.close(1)
        harness.desktop.close(2)

        #expect(try await harness.run(.undoLayout) == .nothingToDo(.windowsGone))
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 9) == frame(9))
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

    @Test("A move by hand ends the streak; the next snap starts a new one from there")
    func movedByHand() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        _ = try await harness.applied(.snap(.leftHalf))
        let dragged = CGRect(x: 400, y: 300, width: 800, height: 600)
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
