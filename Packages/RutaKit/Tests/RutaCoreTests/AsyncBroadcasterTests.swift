import Testing

@testable import RutaCore

@Suite("AsyncBroadcaster")
struct AsyncBroadcasterTests {
    @Test("Every listener receives every value, in order")
    func fanOut() async {
        let broadcaster = AsyncBroadcaster<Int>()
        let first = broadcaster.stream()
        let second = broadcaster.stream()

        for value in 1...3 {
            broadcaster.yield(value)
        }
        broadcaster.finish()

        #expect(await Array(first) == [1, 2, 3])
        #expect(await Array(second) == [1, 2, 3])
    }

    @Test("A listener only receives values yielded after it subscribed")
    func lateSubscriber() async {
        let broadcaster = AsyncBroadcaster<String>()
        broadcaster.yield("missed")
        let stream = broadcaster.stream()
        broadcaster.yield("seen")
        broadcaster.finish()

        #expect(await Array(stream) == ["seen"])
    }

    @Test("Streams created after finish end immediately")
    func afterFinish() async {
        let broadcaster = AsyncBroadcaster<Int>()
        broadcaster.finish()
        let stream = broadcaster.stream()
        broadcaster.yield(1)

        #expect(await Array(stream).isEmpty)
        #expect(broadcaster.listenerCount == 0)
    }

    @Test("Cancelling a listener's task unregisters it")
    func cancellationUnregisters() async {
        let broadcaster = AsyncBroadcaster<Int>()
        let stream = broadcaster.stream()
        #expect(broadcaster.listenerCount == 1)

        let consumer = Task {
            for await _ in stream {}
        }
        consumer.cancel()
        await consumer.value

        #expect(broadcaster.listenerCount == 0)
    }
}

extension Array {
    /// Collects an async sequence that finishes.
    init<S: AsyncSequence>(_ sequence: S) async where S.Element == Element, S.Failure == Never {
        var result: [Element] = []
        for await element in sequence {
            result.append(element)
        }
        self = result
    }
}
