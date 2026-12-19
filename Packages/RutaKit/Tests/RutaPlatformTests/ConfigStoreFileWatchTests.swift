import Dispatch
import Foundation
import System
import Testing

@testable import RutaCore
@testable import RutaPlatform

/// The two primitives `FileConfigStore` builds its watching on.
@Suite("FileSystemWatch and FileIdentity")
struct ConfigStoreFileWatchTests {
    @Test("A watch calls back once when it goes live, then after each change")
    func callbacks() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        try file.overwriteInPlace(with: "{}")
        let callbacks = AsyncBroadcaster<Void>()
        let live = callbacks.stream()

        let watch = try FileSystemWatch(
            url: file.url, events: .write, queue: DispatchSerialQueue(label: "FileSystemWatchTests")
        ) { callbacks.yield(()) }

        #expect(await firstElements(1, of: live) != nil)
        // The kernel is watching now, so this write must raise an event.
        let changed = callbacks.stream()
        try file.append(" ")
        #expect(await firstElements(1, of: changed) != nil)
        withExtendedLifetime(watch) {}
    }

    @Test("Watching a missing file throws noSuchFileOrDirectory")
    func missingFile() {
        let file = TemporaryConfigFile()
        #expect(throws: Errno.noSuchFileOrDirectory) {
            try FileSystemWatch(
                url: file.url, events: .write, queue: DispatchSerialQueue(label: "FileSystemWatchTests")
            ) {}
        }
    }

    @Test("A watch knows which file it opened")
    func watchIdentity() throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        try file.overwriteInPlace(with: "{}")
        let watch = try FileSystemWatch(
            url: file.url, events: .write, queue: DispatchSerialQueue(label: "FileSystemWatchTests")
        ) {}
        #expect(watch.identity == FileIdentity(path: file.path))
    }

    @Test("An in-place write keeps the path's identity; an atomic save changes it")
    func identityAcrossSaves() throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        try file.overwriteInPlace(with: "{}")
        let original = try #require(FileIdentity(path: file.path))

        try file.overwriteInPlace(with: "{ }")
        #expect(FileIdentity(path: file.path) == original)

        try file.replaceAtomically(with: "{}")
        #expect(FileIdentity(path: file.path) != original)
    }

    @Test("A missing path has no identity")
    func missingIdentity() {
        #expect(FileIdentity(path: TemporaryConfigFile().path) == nil)
    }
}
