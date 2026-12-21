import CoreGraphics
import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Dispatcher: outcomes", .timeLimit(.minutes(1)))
struct DispatcherOutcomeTests {
    typealias F = Fixtures

    nonisolated static let focusedCommands: [RutaCommand] = [.snap(.leftHalf), .restore, .toggleMark]
    nonisolated static let tileCommands: [RutaCommand] = [.tile(.frontmostApp), .tile(.allVisible)]

    @Test("Without Accessibility access, commands ask for it", arguments: focusedCommands + tileCommands)
    func noAccess(command: RutaCommand) async throws {
        let desktop = FakeDesktop(windows: F.cascade(2))
        desktop.setAccess(.none)
        let harness = await DispatcherHarness(desktop)
        let outcome = try await harness.run(command)
        #expect(outcome == .needsAccessibility)
        #expect(outcome.feedback == .requestAccess)
    }

    @Test(
        "An app that refuses access is named, when the command is about it",
        arguments: focusedCommands + [.tile(.frontmostApp)])
    func appRefused(command: RutaCommand) async throws {
        let desktop = FakeDesktop(windows: F.cascade(2))
        desktop.setAccess(.someApps, refusing: [F.terminal.pid])
        let harness = await DispatcherHarness(desktop)
        let outcome = try await harness.run(command)
        #expect(outcome == .accessDenied(F.terminal))
        #expect(outcome.feedback == .alert)
    }

    @Test("Tiling everything skips an app that refuses access and tiles the rest")
    func refusingAppSkipped() async throws {
        let desktop = FakeDesktop(windows: F.cascade(2) + F.cascade(2, of: F.notes, from: 3))
        desktop.setAccess(.someApps, refusing: [F.terminal.pid])
        let harness = await DispatcherHarness(desktop)
        let layout = try await harness.applied(.tile(.allVisible))
        #expect(Set(layout.plan.windowIDs.map(\.rawValue)) == [3, 4])
    }

    @Test("No focused window: nothing to do", arguments: focusedCommands)
    func noFocusedWindow(command: RutaCommand) async throws {
        let desktop = FakeDesktop(windows: F.cascade(2))
        desktop.activateWithoutFocus(F.terminal)
        let harness = await DispatcherHarness(desktop)
        let outcome = try await harness.run(command)
        #expect(outcome == .nothingToDo(.noFocusedWindow))
        #expect(outcome.feedback == .alert)
    }

    @Test("A focused window of an ignored app is left alone", arguments: focusedCommands)
    func ignoredFocusedWindow(command: RutaCommand) async throws {
        let harness = await DispatcherHarness(
            FakeDesktop(windows: F.cascade(1)), config: RutaConfig(ignoredBundleIDs: ["com.apple.Terminal"]))
        #expect(try await harness.run(command) == .nothingToDo(.ignoredApp("com.apple.Terminal")))
    }

    @Test("Tiling an ignored frontmost app says it's ignored, as snapping its window does")
    func ignoredFrontmostApp() async throws {
        let harness = await DispatcherHarness(
            FakeDesktop(windows: F.cascade(2)), config: RutaConfig(ignoredBundleIDs: ["com.apple.Terminal"]))
        #expect(try await harness.run(.tile(.frontmostApp)) == .nothingToDo(.ignoredApp("com.apple.Terminal")))
        #expect(try await harness.run(.snap(.leftHalf)) == .nothingToDo(.ignoredApp("com.apple.Terminal")))
    }

    @Test("Nothing to tile: no windows, no app in front, no marks")
    func nothingToTile() async throws {
        let harness = await DispatcherHarness(FakeDesktop())
        #expect(try await harness.run(.tile(.allVisible)) == .nothingToDo(.noWindowsInScope))
        #expect(try await harness.run(.tile(.frontmostApp)) == .nothingToDo(.noFrontmostApp))
        #expect(try await harness.run(.tile(.marked)) == .nothingToDo(.noMarkedWindows))
    }

    @Test("Some windows refuse to move: applied, with the failures listed")
    func partialFailure() async throws {
        let desktop = FakeDesktop(windows: F.cascade(3))
        desktop.makeUnmovable(2)
        let harness = await DispatcherHarness(desktop)
        let outcome = try await harness.run(.tile(.frontmostApp))
        guard case .applied(let layout) = outcome else {
            Issue.record("Expected an applied layout, got \(outcome)")
            return
        }
        #expect(layout.failures == [WindowID(rawValue: 2): .notMovable])
        #expect(outcome.feedback == .alert)
    }

    @Test("Marking toggles the focused window")
    func toggleMark() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(2)))
        let id = WindowID(rawValue: 1)
        #expect(try await harness.run(.toggleMark) == .markChanged(id, isMarked: true))
        #expect(harness.marks.ids == [id])
        #expect(try await harness.run(.toggleMark) == .markChanged(id, isMarked: false))
        #expect(harness.marks.ids.isEmpty)
    }

    @Test("Clearing marks reports how many there were, or that there were none")
    func clearMarks() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(2)))
        #expect(try await harness.run(.clearMarks) == .nothingToDo(.noMarkedWindows))
        harness.marks.toggle(WindowID(rawValue: 1))
        harness.marks.toggle(WindowID(rawValue: 2))
        let outcome = try await harness.run(.clearMarks)
        #expect(outcome == .marksCleared(count: 2))
        #expect(outcome.feedback == .silent)
        #expect(harness.marks.ids.isEmpty)
    }

    @Test("A group that was deleted has nothing to tile")
    func unknownGroup() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(2)))
        let id = AppGroup(name: "Gone", apps: []).id
        #expect(try await harness.run(.tile(.group(id))) == .nothingToDo(.unknownGroup(id)))
    }

    @Test("Every result is published and the last one kept")
    func results() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        let observer = harness.dispatcher.results()
        harness.dispatcher.submit(.snap(.leftHalf))
        var iterator = observer.makeAsyncIterator()
        let result = try #require(await iterator.next())
        #expect(result.command == .snap(.leftHalf))
        #expect(harness.dispatcher.lastResult == result)
    }

    @Test("The last applied result survives commands that did nothing")
    func lastApplied() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        #expect(harness.dispatcher.lastAppliedResult == nil)
        let outcome = try await harness.run(.snap(.leftHalf))
        #expect(harness.dispatcher.lastAppliedResult == CommandResult(command: .snap(.leftHalf), outcome: outcome))

        #expect(try await harness.run(.clearMarks) == .nothingToDo(.noMarkedWindows))
        #expect(harness.dispatcher.lastResult?.command == .clearMarks)
        #expect(harness.dispatcher.lastAppliedResult?.command == .snap(.leftHalf))
    }
}

@Suite("Command outcomes")
struct CommandOutcomeTests {
    let layout = AppliedLayout(
        plan: LayoutPlan([
            Placement(windowID: WindowID(rawValue: 1), frame: .zero),
            Placement(windowID: WindowID(rawValue: 2), frame: .zero),
        ]),
        report: ApplyReport(outcomes: [
            WindowID(rawValue: 1): .placed(actualFrame: .zero), WindowID(rawValue: 2): .failed(.appUnresponsive),
        ]),
        shape: GridShape(rows: 1, columns: 2), variant: 1)

    /// Windows 1 and 3 moved, 2 failed, and the report says nothing about 4.
    let unreported = AppliedLayout(
        plan: LayoutPlan((1...4).map { Placement(windowID: WindowID(rawValue: $0), frame: .zero) }),
        report: ApplyReport(outcomes: [
            WindowID(rawValue: 3): .placed(actualFrame: .zero), WindowID(rawValue: 2): .failed(.notMovable),
            WindowID(rawValue: 1): .placed(actualFrame: .zero),
        ]),
        shape: GridShape(rows: 2, columns: 2))

    @Test("Failures are the windows that didn't move")
    func failures() {
        #expect(layout.failures == [WindowID(rawValue: 2): .appUnresponsive])
    }

    @Test("Every window moved only when each has a placed outcome")
    func movedEveryWindow() {
        let placed = ApplyReport(outcomes: [WindowID(rawValue: 1): .placed(actualFrame: .zero)])
        let one = LayoutPlan([Placement(windowID: WindowID(rawValue: 1), frame: .zero)])
        #expect(AppliedLayout(plan: one, report: placed).movedEveryWindow)
        #expect(AppliedLayout(plan: LayoutPlan(), report: ApplyReport()).movedEveryWindow)
        #expect(!layout.movedEveryWindow)
        #expect(!unreported.movedEveryWindow)
        #expect(!AppliedLayout(plan: one, report: ApplyReport()).movedEveryWindow)
    }

    @Test(
        "Feedback: quiet on success or a drop that was a resize, an alert otherwise, a request when access is missing")
    func feedback() {
        let complete = AppliedLayout(plan: LayoutPlan(), report: ApplyReport())
        #expect(CommandOutcome.applied(complete).feedback == .silent)
        #expect(CommandOutcome.applied(layout).feedback == .alert)
        #expect(CommandOutcome.applied(unreported).feedback == .alert)
        #expect(CommandOutcome.markChanged(WindowID(rawValue: 1), isMarked: true).feedback == .silent)
        #expect(CommandOutcome.marksCleared(count: 1).feedback == .silent)
        #expect(CommandOutcome.nothingToDo(.nothingToUndo).feedback == .alert)
        #expect(CommandOutcome.nothingToDo(.windowGone).feedback == .alert)
        // A drop that turned out to be the user resizing the window: they
        // never asked for a snap.
        #expect(CommandOutcome.nothingToDo(.windowBeingResized).feedback == .silent)
        #expect(CommandOutcome.accessDenied(Fixtures.chrome).feedback == .alert)
        #expect(CommandOutcome.needsAccessibility.feedback == .requestAccess)
    }

    @Test("The log line names windows by ID and the failure")
    func description() {
        #expect(
            CommandOutcome.applied(layout).description
                == "applied: moved 1 of 2 windows (1×2, variant 1); window#2 appUnresponsive")
        #expect(
            CommandOutcome.nothingToDo(.noFocusedWindow).description == "nothing to do: no focused window Ruta may move"
        )
    }

    @Test("A window the report says nothing about counts as not moved, and is named")
    func unreportedDescription() {
        #expect(
            unreported.description == "moved 2 of 4 windows (2×2, variant 0); window#2 notMovable; window#4 notReported"
        )
    }
}
