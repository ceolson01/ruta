import Dispatch
import E2ECheck
import Foundation

/// Waits for Ruta Dev to write a fresh `windows.json`.
///
/// Ruta replaces the file atomically (write a new file, rename it over the
/// old one), so the *directory* changes and the file itself is never edited. A
/// kernel watch on the directory (`DispatchSource`) therefore wakes this up the
/// moment a dump lands, with no polling.
///
/// A dump is "fresh" when the file isn't the one that was there before the
/// request: a different inode or modification time. The dump's own `writtenAt`
/// only has one-second resolution, too coarse to tell two dumps in a row apart.
actor DumpWatcher {
    /// Identifies one version of the dump file.
    private struct Version: Equatable {
        let inode: UInt64
        let modified: Date
    }

    private let fileURL: URL
    private let source: any DispatchSourceFileSystemObject
    private let events: AsyncStream<Void>

    /// Watches the directory of `fileURL`, creating it if Ruta never has.
    init(fileURL: URL) throws {
        self.fileURL = fileURL
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let descriptor = open(directory.path, O_EVTONLY)
        guard descriptor >= 0 else {
            throw E2EError("Can't watch \(directory.path): \(String(cString: strerror(errno))).")
        }

        // One pending event is enough: a wake-up only means "look again".
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .rename, .extend, .link], queue: .global())
        source.setEventHandler { continuation.yield() }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
        self.events = stream
    }

    /// Stops watching. Call it when the run is over.
    func stop() {
        source.cancel()
    }

    /// Asks for a dump by running `request`, and returns the dump that results.
    ///
    /// The version before the request is noted first, so a dump that lands
    /// instantly can't be mistaken for an old one.
    func dump(timeout: Double = 15, requestedBy request: @Sendable () async throws -> Void) async throws -> Dump {
        let before = currentVersion()
        try await request()
        return try await withDeadline(timeout, waitingFor: "Ruta Dev to write the dump") { [self] in
            try await nextDump(after: before)
        }
    }

    private func nextDump(after before: Version?) async throws -> Dump {
        while true {
            if let now = currentVersion(), now != before {
                return try Dump.decode(Data(contentsOf: fileURL))
            }
            var woken = false
            for await _ in events {
                woken = true
                break
            }
            guard woken else { throw CancellationError() }
        }
    }

    private func currentVersion() -> Version? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
            let inode = attributes[.systemFileNumber] as? UInt64,
            let modified = attributes[.modificationDate] as? Date
        else { return nil }
        return Version(inode: inode, modified: modified)
    }
}
