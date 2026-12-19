/// Runs items one at a time, in the order they were submitted.
///
/// Built on an `AsyncStream` that one long-lived task consumes: ``submit(_:)``
/// appends to the stream, and the task takes the next item only after the
/// previous one has been completely processed, however many times processing
/// suspends. Nothing waits on a timer or checks for work: the task simply
/// sleeps in `for await` until an item arrives.
///
/// ``CommandDispatcher`` uses it so that two quick hotkey presses never
/// interleave their Accessibility reads and writes, and ``ConfigController``
/// uses it so saves reach the disk in order.
///
/// ## Lifecycle
/// Items submitted before ``start(_:)`` wait in the stream until it's called.
/// ``stop()`` is final: it drops anything still waiting, cancels the item in
/// progress (cancellation is cooperative, so work already handed to another
/// actor may still finish), and ignores later submissions.
final class SerialQueue<Item: Sendable> {
    private let items: AsyncStream<Item>
    private let continuation: AsyncStream<Item>.Continuation
    /// The task that consumes ``items``; nil before ``start(_:)`` and after ``stop()``.
    private var worker: Task<Void, Never>?
    private var isStopped = false

    /// - Parameter bufferingPolicy: What the queue keeps while an item is in
    ///   progress. Unbounded by default, so nothing submitted is lost;
    ///   `.bufferingNewest(1)` suits work where only the latest item matters,
    ///   such as saving a value that keeps changing.
    init(bufferingPolicy: AsyncStream<Item>.Continuation.BufferingPolicy = .unbounded) {
        (items, continuation) = AsyncStream.makeStream(of: Item.self, bufferingPolicy: bufferingPolicy)
    }

    /// Stops the worker, so a queue that's released never leaves its task
    /// waiting for items that can't arrive.
    isolated deinit {
        stop()
    }

    /// Adds `item` to the end of the queue.
    ///
    /// - Returns: False when the queue has stopped and the item was dropped.
    @discardableResult
    func submit(_ item: Item) -> Bool {
        if case .terminated = continuation.yield(item) {
            return false
        }
        return true
    }

    /// Starts processing items with `process`, one at a time. Does nothing if
    /// the queue is already running or has stopped.
    ///
    /// - Parameter process: Called for each item, on the main actor. The next
    ///   item waits until it returns. Capture the owner weakly: the queue
    ///   keeps `process` for as long as it runs.
    func start(_ process: @escaping @MainActor (Item) async -> Void) {
        guard worker == nil, !isStopped else { return }
        let items = items
        worker = Task {
            for await item in items {
                // stop() cancels this task, but the stream still hands out
                // items buffered before it finished. Those are dropped.
                guard !Task.isCancelled else { return }
                await process(item)
            }
        }
    }

    /// Stops for good: see "Lifecycle" above. Safe to call more than once.
    func stop() {
        isStopped = true
        continuation.finish()
        worker?.cancel()
        worker = nil
    }
}
