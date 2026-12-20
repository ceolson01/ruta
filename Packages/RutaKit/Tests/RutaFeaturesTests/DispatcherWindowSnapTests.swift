import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Dispatcher: snapping a dropped window", .timeLimit(.minutes(1)))
struct DispatcherWindowSnapTests {
    typealias F = Fixtures

    let planner = SnapPlanner(gaps: GapOptions(), options: SnapOptions())

    /// Two Terminal windows; window 1 is focused.
    func harness(displays: [Display] = [F.mainDisplay]) async -> DispatcherHarness {
        await DispatcherHarness(FakeDesktop(displays: displays, windows: F.cascade(2)))
    }

    func request(
        _ window: UInt32, _ action: SnapAction, on display: Display = F.mainDisplay, before frame: CGRect? = nil,
        owner: RunningApplication = F.terminal
    ) -> WindowSnapRequest {
        WindowSnapRequest(
            window: WindowID(rawValue: window), owner: owner.pid, action: action, display: display.id,
            frameBeforeDrag: frame)
    }

    @Test("A dropped window snaps, though another window is focused")
    func snapsUnfocusedWindow() async throws {
        let harness = await harness()
        let start = try #require(harness.desktop.frame(of: 2))
        let result = try await harness.drop(request(2, .leftHalf))
        let expected = try #require(planner.frame(for: .leftHalf, variant: 0, window: start, on: F.mainDisplay))
        #expect(harness.desktop.frame(of: 2) == expected)
        #expect(harness.desktop.frame(of: 1) == F.cascadeFrame(1, on: F.mainDisplay))
        #expect(result.command == .snap(.leftHalf))
        guard case .applied(let layout) = result.outcome else {
            Issue.record("Expected a layout, got \(result.outcome)")
            return
        }
        #expect(layout.plan == LayoutPlan([Placement(windowID: WindowID(rawValue: 2), frame: expected)]))
    }

    @Test("It snaps on the display named, though the window still overlaps another more")
    func snapsOnNamedDisplay() async throws {
        let harness = await harness(displays: [F.mainDisplay, F.sideDisplay])
        // Dropped on the side display's right edge, while mostly on the main one.
        harness.desktop.move(2, to: CGRect(x: 1500, y: 300, width: 700, height: 500))
        _ = try await harness.drop(request(2, .rightHalf, on: F.sideDisplay))
        let frame = try #require(harness.desktop.frame(of: 2))
        #expect(F.sideDisplay.visibleFrame.contains(frame))
        #expect(frame.maxX == F.sideDisplay.usableFrame(gaps: GapOptions()).maxX)
    }

    @Test("Undo puts the window back where it was before the drag")
    func undoGoesBackBeforeDrag() async throws {
        let harness = await harness()
        let beforeDrag = try #require(harness.desktop.frame(of: 2))
        // The user drags the window to the left edge…
        harness.desktop.move(2, to: CGRect(x: -300, y: 400, width: 700, height: 500))
        // …and drops it there.
        _ = try await harness.drop(request(2, .leftHalf, before: beforeDrag))
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 2) == beforeDrag)
    }

    @Test("Without a frame from before the drag, undo goes back to where it was dropped")
    func undoWithoutFrameBeforeDrag() async throws {
        let harness = await harness()
        let dropped = CGRect(x: -300, y: 400, width: 700, height: 500)
        harness.desktop.move(2, to: dropped)
        _ = try await harness.drop(request(2, .leftHalf))
        _ = try await harness.applied(.undoLayout)
        #expect(harness.desktop.frame(of: 2) == dropped)
    }

    @Test("A window Ruta placed before the drag keeps its Restore frame from before then")
    func restoreKeepsStreak() async throws {
        let harness = await harness()
        let original = try #require(harness.desktop.frame(of: 1))
        _ = try await harness.applied(.snap(.rightHalf))
        let snapped = try #require(harness.desktop.frame(of: 1))
        // Dragged from where Ruta left it to the left edge, and dropped.
        harness.desktop.move(1, to: CGRect(x: -200, y: 400, width: snapped.width, height: snapped.height))
        _ = try await harness.drop(request(1, .leftHalf, before: snapped))
        _ = try await harness.applied(.restore)
        #expect(harness.desktop.frame(of: 1) == original)
    }

    @Test("Pressing the action's hotkey after a drop cycles on to the next size")
    func hotkeyCyclesAfterDrop() async throws {
        let harness = await harness()
        _ = try await harness.drop(request(1, .leftHalf))
        #expect(try await harness.applied(.snap(.leftHalf)).variant == 1)
    }

    @Test("A drop always takes the first size")
    func dropTakesFirstSize() async throws {
        let harness = await harness()
        _ = try await harness.applied(.snap(.leftHalf))
        let result = try await harness.drop(request(1, .leftHalf))
        guard case .applied(let layout) = result.outcome else {
            Issue.record("Expected a layout, got \(result.outcome)")
            return
        }
        #expect(layout.variant == 0)
        let width = try #require(harness.desktop.frame(of: 1)).width
        #expect(abs(width - F.mainArea.width / 2) < 8)
    }

    @Test("A window that closed before the drop landed has nothing to snap")
    func windowGone() async throws {
        let harness = await harness()
        harness.desktop.close(2)
        #expect(try await harness.drop(request(2, .leftHalf)).outcome == .nothingToDo(.windowGone))
    }

    @Test("An ignored app's window isn't snapped")
    func ignoredApp() async throws {
        let harness = await harness()
        harness.configuration.update { $0.ignoredBundleIDs = [F.terminal.bundleID ?? ""] }
        let start = harness.desktop.frame(of: 2)
        let outcome = try await harness.drop(request(2, .leftHalf)).outcome
        #expect(outcome == .nothingToDo(.ignoredApp("com.apple.Terminal")))
        #expect(harness.desktop.frame(of: 2) == start)
    }

    @Test("A display unplugged before the drop landed has nothing to snap to")
    func displayGone() async throws {
        let harness = await harness()
        let outcome = try await harness.drop(request(2, .leftHalf, on: F.sideDisplay)).outcome
        #expect(outcome == .nothingToDo(.actionNotApplicable(.leftHalf)))
    }

    @Test("Without Accessibility access, the drop asks for it")
    func needsAccess() async throws {
        let harness = await harness()
        harness.desktop.setAccess(.none)
        #expect(try await harness.drop(request(2, .leftHalf)).outcome == .needsAccessibility)
    }

    @Test("An app that refuses Ruta's requests counts as gone")
    func refusingApp() async throws {
        let harness = await harness()
        harness.desktop.setAccess(.someApps, refusing: [F.terminal.pid])
        #expect(try await harness.drop(request(2, .leftHalf)).outcome == .nothingToDo(.windowGone))
    }
}

extension DispatcherHarness {
    /// Submits `request` and returns its result.
    func drop(_ request: WindowSnapRequest) async throws -> CommandResult {
        dispatcher.submit(request)
        return try await nextResult()
    }
}
