import Testing

@testable import RutaFeatures

@Suite("Serial queue", .timeLimit(.minutes(1)))
struct SerialQueueTests {
    @Test("Items are processed one at a time, in order")
    func inOrder() async {
        let queue = SerialQueue<Int>()
        let (done, finish) = AsyncStream.makeStream(of: [String].self)
        var log: [String] = []
        queue.start { item in
            log.append("start \(item)")
            await Task.yield()
            log.append("end \(item)")
            if item == 3 { finish.yield(log) }
        }
        for item in 1...3 {
            queue.submit(item)
        }
        var iterator = done.makeAsyncIterator()
        #expect(await iterator.next() == ["start 1", "end 1", "start 2", "end 2", "start 3", "end 3"])
    }

    @Test("After stop, submissions are refused")
    func stopped() {
        let queue = SerialQueue<Int>()
        #expect(queue.submit(1))
        queue.stop()
        #expect(!queue.submit(2))
    }

    @Test("Stop drops the items still waiting")
    func stopDrops() async {
        let queue = SerialQueue<Int>()
        var processed: [Int] = []
        for item in 1...3 {
            queue.submit(item)
        }
        queue.start { item in processed.append(item) }
        queue.stop()
        await queue.waitUntilDone()
        #expect(processed.isEmpty)
    }

    @Test("Finish runs the items still waiting, refuses new ones, and can be waited for")
    func finishDrains() async {
        let queue = SerialQueue<Int>()
        var processed: [Int] = []
        for item in 1...3 {
            queue.submit(item)
        }
        queue.start { item in
            await Task.yield()
            processed.append(item)
        }
        queue.finish()
        #expect(!queue.submit(4))
        await queue.waitUntilDone()
        #expect(processed == [1, 2, 3])
    }

    @Test("A queue that never started has nothing to wait for")
    func neverStarted() async {
        let queue = SerialQueue<Int>()
        queue.submit(1)
        queue.finish()
        await queue.waitUntilDone()
        queue.start { _ in Issue.record("A finished queue must not start") }
        await queue.waitUntilDone()
    }
}
