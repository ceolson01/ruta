import Foundation
import Testing

@testable import E2EDriver

@Suite("Splitting a pipe's output into lines")
struct LineSplitterTests {
    @Test("A line split across reads comes out once it's whole")
    func partialLine() {
        var splitter = LineSplitter()
        #expect(splitter.append(Data("rea".utf8)).isEmpty)
        #expect(splitter.append(Data("dy 6\nclo".utf8)) == ["ready 6"])
        #expect(splitter.append(Data("sed E2E 4\n".utf8)) == ["closed E2E 4"])
    }

    @Test("Several lines in one read come out in order, empty lines included")
    func severalLines() {
        var splitter = LineSplitter()
        #expect(splitter.append(Data("one\n\ntwo\n".utf8)) == ["one", "", "two"])
    }

    @Test("Text after the last newline is the last line when the pipe closes")
    func unfinishedTail() {
        var splitter = LineSplitter()
        _ = splitter.append(Data("ready 3\nbye".utf8))
        #expect(splitter.finish() == "bye")
        #expect(splitter.finish() == nil)
    }

    @Test("A pipe that ends on a newline leaves no last line")
    func cleanEnd() {
        var splitter = LineSplitter()
        _ = splitter.append(Data("ready 3\n".utf8))
        #expect(splitter.finish() == nil)
    }
}

@Suite("Reading lines from pipes")
struct IncomingLinesTests {
    private static func firstLine(of lines: AsyncStream<String>) async -> String? {
        for await line in lines { return line }
        return nil
    }

    /// The run that found this: the first host went quiet after "closed E2E 4",
    /// and the second host's "ready 3" waited behind it until the wait timed
    /// out. A quiet pipe must not hold up another pipe's lines.
    @Test("One pipe's lines arrive while another pipe is silent")
    func silentPipeDoesNotBlockAnother() async throws {
        let quiet = Pipe()
        let chatty = Pipe()
        let quietLines = quiet.fileHandleForReading.incomingLines()
        let waitingOnQuiet = Task { await Self.firstLine(of: quietLines) }
        let chattyLines = chatty.fileHandleForReading.incomingLines()

        try chatty.fileHandleForWriting.write(contentsOf: Data("ready 3\n".utf8))
        let line = try await withDeadline(2, waitingFor: "the line from the second pipe") {
            await Self.firstLine(of: chattyLines)
        }
        #expect(line == "ready 3")

        try quiet.fileHandleForWriting.close()
        #expect(await waitingOnQuiet.value == nil)
    }

    @Test("The stream ends when the writer closes, after its unfinished last line")
    func endsOnClose() async throws {
        let pipe = Pipe()
        let lines = pipe.fileHandleForReading.incomingLines()
        try pipe.fileHandleForWriting.write(contentsOf: Data("ready 6\ncl".utf8))
        try pipe.fileHandleForWriting.close()
        let all = try await withDeadline(2, waitingFor: "the pipe to close") {
            var collected: [String] = []
            for await line in lines { collected.append(line) }
            return collected
        }
        #expect(all == ["ready 6", "cl"])
    }
}
