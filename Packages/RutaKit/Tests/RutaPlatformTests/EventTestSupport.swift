/// The first `count` elements of `stream`, or nil if they don't all arrive
/// within `timeout` (or the stream ends first).
///
/// A bounded wait, so a missing event fails the test quickly instead of hanging
/// it. It consumes the stream: call it once per stream.
func firstElements<Element: Sendable>(
    _ count: Int,
    of stream: AsyncStream<Element>,
    within timeout: Duration = .seconds(5)
) async -> [Element]? {
    await withTaskGroup(of: [Element]?.self) { group in
        group.addTask {
            var collected: [Element] = []
            for await element in stream {
                collected.append(element)
                if collected.count == count { return collected }
            }
            return nil
        }
        group.addTask {
            try? await Task.sleep(for: timeout)
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}

/// Every element of `stream` until it ends, or nil if it doesn't end within
/// `timeout`.
func allElements<Element: Sendable>(
    of stream: AsyncStream<Element>,
    within timeout: Duration = .seconds(5)
) async -> [Element]? {
    await withTaskGroup(of: [Element]?.self) { group in
        group.addTask {
            var collected: [Element] = []
            for await element in stream {
                collected.append(element)
            }
            return collected
        }
        group.addTask {
            try? await Task.sleep(for: timeout)
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}
