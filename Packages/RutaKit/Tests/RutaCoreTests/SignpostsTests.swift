import Testing
import os

@testable import RutaCore

@Suite("Signposts")
struct SignpostsTests {
    @Test("An interval runs its work once and returns what the work returned")
    func runsTheWorkOnce() {
        var runs = 0
        let result = OSSignposter.ruta(.layout).withInterval("Test", "detail") {
            runs += 1
            return 42
        } summary: {
            "\($0)"
        }

        #expect(result == 42)
        #expect(runs == 1)
    }

    @Test("While nothing records signposts, neither message is made")
    func messagesAreMadeOnlyWhenRecorded() {
        // The messages name apps and count windows: work that's wasted on
        // every command and mouse event unless Instruments is recording.
        var messagesMade = 0
        func detail() -> String {
            messagesMade += 1
            return "detail"
        }

        let result = OSSignposter.disabled.withInterval("Test", detail()) {
            "done"
        } summary: { _ in
            messagesMade += 1
            return "summary"
        }

        #expect(result == "done")
        #expect(messagesMade == 0)
    }
}
