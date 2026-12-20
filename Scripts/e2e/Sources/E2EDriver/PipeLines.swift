import Foundation
import Synchronization

/// Turns the chunks a pipe delivers into whole lines.
///
/// A read returns whatever bytes have arrived, which can be half a line, or
/// several lines at once. This keeps the unfinished part until its newline
/// comes. Lines end in `\n`, the only ending the window host writes.
struct LineSplitter {
    private var pending = Data()

    /// Adds `chunk` and returns the lines it completed, oldest first, without
    /// their newlines.
    mutating func append(_ chunk: Data) -> [String] {
        pending.append(chunk)
        var lines: [String] = []
        while let newline = pending.firstIndex(of: UInt8(ascii: "\n")) {
            lines.append(String(decoding: pending[pending.startIndex..<newline], as: UTF8.self))
            pending.removeSubrange(pending.startIndex...newline)
        }
        return lines
    }

    /// The text after the last newline, once the pipe has closed: a last line
    /// the writer didn't end. Nil if there's none.
    mutating func finish() -> String? {
        defer { pending.removeAll() }
        return pending.isEmpty ? nil : String(decoding: pending, as: UTF8.self)
    }
}

extension FileHandle {
    /// The lines read from this handle, as each one arrives. The stream ends
    /// when the writer closes its end.
    ///
    /// `bytes.lines` looks like the same thing, but its reads share one
    /// queue. While one handle has nothing to say, its pending read holds that
    /// queue, so another handle's lines wait behind it: with two hosts, the
    /// second host's "ready" sat unread until the quiet first host spoke again.
    /// `readabilityHandler` is a dispatch source of this handle's own, so each
    /// handle is read the moment it has data, whatever other handles are
    /// doing. It's an event, not a loop that asks.
    ///
    /// Call this once per handle: it takes over the handle's
    /// `readabilityHandler`.
    func incomingLines() -> AsyncStream<String> {
        let (stream, continuation) = AsyncStream.makeStream(of: String.self)
        // The handler runs on a dispatch queue, one call at a time for this
        // handle; the mutex is what lets Swift see that the buffer is safe
        // to share with it.
        let splitter = Mutex(LineSplitter())
        readabilityHandler = { handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else {
                // Empty means end of file: the writer closed its end.
                if let last = splitter.withLock({ $0.finish() }) { continuation.yield(last) }
                handle.readabilityHandler = nil
                continuation.finish()
                return
            }
            for line in splitter.withLock({ $0.append(chunk) }) { continuation.yield(line) }
        }
        return stream
    }
}
