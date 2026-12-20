import Foundation
import Testing

@testable import E2ECheck
@testable import E2EDriver

/// The watcher against a stand-in for Ruta: a task that replaces a file
/// atomically, the way Ruta writes its dump.
@Suite("Waiting for a dump")
struct DumpWatcherTests {
    private func scratchFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: "ruta-e2e-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "windows.json")
    }

    /// What the stand-in writes as the fresh dump.
    private static let json = Data(
        #"{"schemaVersion":1,"accessibility":"allApps","displays":[],"windows":[]}"#.utf8)
    /// An earlier dump, different in content so a test can tell which it read.
    private static let staleJSON = Data(
        #"{"schemaVersion":1,"accessibility":"none","displays":[],"windows":[]}"#.utf8)

    /// What Ruta does: write a temporary file, then rename it over the dump.
    private static func replaceAtomically(_ url: URL, with data: Data = json) throws {
        try data.write(to: url, options: .atomic)
    }

    @Test("A dump written after the request is returned")
    func freshDump() async throws {
        let url = try scratchFile()
        let watcher = try DumpWatcher(fileURL: url)
        let dump = try await watcher.dump { try Self.replaceAtomically(url) }
        #expect(dump.accessibility == "allApps")
        await watcher.stop()
    }

    @Test("A dump from before the request doesn't count; the next one does")
    func staleDumpIgnored() async throws {
        let url = try scratchFile()
        try Self.replaceAtomically(url, with: Self.staleJSON)
        let watcher = try DumpWatcher(fileURL: url)
        // The request writes nothing at first: the old file must not satisfy
        // the wait. The result has the fresh content, never the stale one.
        let dump = try await watcher.dump(timeout: 5) {
            Task { try? Self.replaceAtomically(url) }
        }
        #expect(dump.accessibility == "allApps")
        await watcher.stop()
    }

    @Test("An existing dump and a request that writes nothing time out")
    func staleDumpAloneTimesOut() async throws {
        let url = try scratchFile()
        try Self.replaceAtomically(url, with: Self.staleJSON)
        let watcher = try DumpWatcher(fileURL: url)
        await #expect(throws: E2EError.self) {
            try await watcher.dump(timeout: 0.3) {}
        }
        await watcher.stop()
    }

    @Test("No dump means a clear timeout, not a hang")
    func timeout() async throws {
        let url = try scratchFile()
        let watcher = try DumpWatcher(fileURL: url)
        await #expect(throws: E2EError.self) {
            try await watcher.dump(timeout: 0.3) {}
        }
        await watcher.stop()
    }
}
