import RutaCore
import Testing

@testable import RutaFeatures

@Suite("Dispatcher: one command at a time", .timeLimit(.minutes(1)))
struct DispatcherSerializationTests {
    typealias F = Fixtures

    /// Lets every task that's ready run before the test continues, so a
    /// command that wrongly started early would have done its reads by now.
    func letReadyTasksRun() async {
        for _ in 0..<20 {
            await Task.yield()
        }
    }

    @Test("A second command waits until the first has finished moving windows")
    func noInterleaving() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(2)))
        let desktop = harness.desktop
        desktop.holdMoves()
        var applyStarts = desktop.applyStartEvents().makeAsyncIterator()

        harness.dispatcher.submit(.snap(.leftHalf))
        harness.dispatcher.submit(.tile(.frontmostApp))
        await applyStarts.next()
        await letReadyTasksRun()

        // The first move is held mid-apply. Had the second command started,
        // its reads would follow the first apply's start.
        let callsWhileHeld = desktop.calls
        let firstApply = try #require(callsWhileHeld.firstIndex { if case .applyStarted = $0 { true } else { false } })
        #expect(!callsWhileHeld[firstApply...].contains { $0.isRead })

        desktop.releaseMoves()
        let first = try await harness.nextResult()
        let second = try await harness.nextResult()
        #expect(first.command == .snap(.leftHalf))
        #expect(second.command == .tile(.frontmostApp))

        // Each command's reads and moves form one unbroken block.
        let calls = desktop.calls
        let finishes = calls.indices.filter { calls[$0] == .applyFinished }
        #expect(finishes.count == 2)
        let secondReads = calls.indices.filter { calls[$0].isRead && $0 > firstApply }
        #expect(secondReads.allSatisfy { $0 > finishes[0] })
    }

    @Test("Commands run in the order they were submitted")
    func order() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(1)))
        let commands: [RutaCommand] = [.snap(.leftHalf), .toggleMark, .snap(.rightHalf), .clearMarks, .undoLayout]
        for command in commands {
            harness.dispatcher.submit(command)
        }
        var finished: [RutaCommand] = []
        for _ in commands {
            finished.append(try await harness.nextResult().command)
        }
        #expect(finished == commands)
    }

    @Test("Queued work runs after the commands before it")
    func queuedWork() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(2)))
        let desktop = harness.desktop
        desktop.holdMoves()
        var applyStarts = desktop.applyStartEvents().makeAsyncIterator()
        let (workDone, workDoneContinuation) = AsyncStream.makeStream(of: Int.self)

        harness.dispatcher.submit(.tile(.frontmostApp))
        harness.dispatcher.submit(named: "Probe") {
            workDoneContinuation.yield(desktop.calls.count)
        }
        await applyStarts.next()
        desktop.releaseMoves()

        var iterator = workDone.makeAsyncIterator()
        let callsBeforeWork = try #require(await iterator.next())
        #expect(desktop.calls[callsBeforeWork - 1] == .applyFinished)
    }

    @Test("Stop drops the commands still waiting, lets the one running finish, and refuses later ones")
    func stopDropsWaiting() async throws {
        let harness = await DispatcherHarness(FakeDesktop(windows: F.cascade(2)))
        let desktop = harness.desktop
        desktop.holdMoves()
        var applyStarts = desktop.applyStartEvents().makeAsyncIterator()

        harness.dispatcher.submit(.snap(.leftHalf))
        harness.dispatcher.submit(.tile(.frontmostApp))
        await applyStarts.next()
        harness.dispatcher.stop()
        harness.dispatcher.submit(.snap(.rightHalf))
        desktop.releaseMoves()

        #expect(try await harness.nextResult().command == .snap(.leftHalf))
        await letReadyTasksRun()
        let applies = desktop.calls.filter { if case .applyStarted = $0 { true } else { false } }
        #expect(applies.count == 1)
        #expect(desktop.calls.last == .applyFinished)
    }

    @Test("Commands submitted before start wait for it")
    func beforeStart() async throws {
        let store = FakeConfigStore()
        let configuration = ConfigController(store: store)
        let desktop = FakeDesktop(windows: F.cascade(1))
        let dispatcher = CommandDispatcher(
            windows: desktop, mover: desktop, screens: desktop, configuration: configuration,
            marks: MarkedWindows(events: FakeEventSource()))
        var results = dispatcher.results().makeAsyncIterator()
        dispatcher.submit(.snap(.maximize))
        await letReadyTasksRun()
        #expect(desktop.calls.isEmpty)

        dispatcher.start()
        let result = try #require(await results.next())
        #expect(result.command == .snap(.maximize))
    }
}
