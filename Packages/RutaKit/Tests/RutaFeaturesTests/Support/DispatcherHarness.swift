import RutaCore
import Testing

@testable import RutaFeatures

/// A started ``CommandDispatcher`` wired to fakes, with a way to run a
/// command and get its outcome.
final class DispatcherHarness {
    let desktop: FakeDesktop
    let store: FakeConfigStore
    let configuration: ConfigController
    let events = FakeEventSource()
    let marks: MarkedWindows
    let dispatcher: CommandDispatcher
    private var results: AsyncStream<CommandResult>.Iterator

    /// A dispatcher for `desktop`, using `config`.
    init(_ desktop: FakeDesktop, config: RutaConfig = .default) async {
        self.desktop = desktop
        store = FakeConfigStore(stored: config)
        configuration = ConfigController(store: store)
        await configuration.start()
        marks = MarkedWindows(events: events)
        marks.start()
        dispatcher = CommandDispatcher(
            windows: desktop, mover: desktop, screens: desktop, configuration: configuration, marks: marks)
        results = dispatcher.results().makeAsyncIterator()
        dispatcher.start()
    }

    /// Submits `command` and returns its outcome.
    @discardableResult
    func run(_ command: RutaCommand) async throws -> CommandOutcome {
        dispatcher.submit(command)
        return try await nextResult().outcome
    }

    /// The next result the dispatcher publishes.
    func nextResult() async throws -> CommandResult {
        // `next(isolation:)` keeps the iterator on the main actor with the
        // harness that owns it, rather than sending it off to run elsewhere.
        var iterator = results
        let result = await iterator.next(isolation: #isolation)
        results = iterator
        return try #require(result)
    }

    /// Returns once every job submitted before this call has run, including
    /// jobs that publish no result, such as a ``RestoreSizeRequest``.
    ///
    /// Queued work runs in order, after everything before it, so the work
    /// queued here running means the rest has finished.
    func waitForQueuedJobs() async {
        await withCheckedContinuation { continuation in
            dispatcher.submit { continuation.resume() }
        }
    }

    /// The layout `command` applied, failing the test if it applied none.
    func applied(
        _ command: RutaCommand, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws
        -> AppliedLayout
    {
        let outcome = try await run(command)
        guard case .applied(let layout) = outcome else {
            Issue.record(
                "Expected \(command.identifier) to apply a layout, got \(outcome)", sourceLocation: sourceLocation)
            throw HarnessError.notApplied(outcome)
        }
        return layout
    }

    enum HarnessError: Error {
        case notApplied(CommandOutcome)
    }
}
