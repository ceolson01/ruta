import Foundation
import Testing

@testable import RutaCore
@testable import RutaPlatform

/// A unique directory per test, removed afterwards.
private struct TempDirectory {
    let url = FileManager.default.temporaryDirectory.appending(
        path: "RutaConfigStoreTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    var file: URL { url.appending(path: "config.json", directoryHint: .notDirectory) }

    func remove() { try? FileManager.default.removeItem(at: url) }
}

/// The first value of `stream`, or nil after `seconds`. A bound so a missed
/// event fails the test instead of hanging it.
private func firstValue(of stream: AsyncStream<RutaConfig>, within seconds: Double = 5) async -> RutaConfig? {
    await withTaskGroup(of: RutaConfig?.self) { group in
        group.addTask {
            var iterator = stream.makeAsyncIterator()
            return await iterator.next()
        }
        group.addTask {
            try? await Task.sleep(for: .seconds(seconds))
            return nil
        }
        let result = await group.next() ?? nil
        group.cancelAll()
        return result
    }
}

@Suite("FileConfigStore")
struct ConfigStoreTests {
    @Test("A missing file loads the default config")
    func missingFile() async throws {
        let directory = TempDirectory()
        defer { directory.remove() }
        let store = FileConfigStore(fileURL: directory.file)
        #expect(try await store.load() == .default)
    }

    @Test("Saving creates the directory and the config loads back")
    func saveThenLoad() async throws {
        let directory = TempDirectory()
        defer { directory.remove() }
        let store = FileConfigStore(fileURL: directory.file)
        var config = RutaConfig.default
        config.grid.maxColumns = 6
        config.groups = [AppGroup(name: "Dev", apps: [AppIdentity(bundleID: "a.b", name: "A")])]
        try await store.save(config)
        #expect(try await store.load() == config)
        #expect(try String(contentsOf: directory.file, encoding: .utf8).contains("\n"))
    }

    @Test("A corrupt file throws and does not become the default")
    func corruptFile() async throws {
        let directory = TempDirectory()
        defer { directory.remove() }
        try FileManager.default.createDirectory(at: directory.url, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: directory.file)
        let store = FileConfigStore(fileURL: directory.file)
        await #expect {
            try await store.load()
        } throws: { error in
            guard case ConfigStoreError.corrupt = error else { return false }
            return true
        }
    }

    @Test("Loading migrates and validates")
    func loadValidates() async throws {
        let directory = TempDirectory()
        defer { directory.remove() }
        try FileManager.default.createDirectory(at: directory.url, withIntermediateDirectories: true)
        try Data(#"{"grid": {"maxColumns": 50}}"#.utf8).write(to: directory.file)
        let store = FileConfigStore(fileURL: directory.file)
        #expect(try await store.load().grid.maxColumns == 8)
    }

    @Test("An external edit is emitted")
    func externalEditEmits() async throws {
        let directory = TempDirectory()
        defer { directory.remove() }
        let store = FileConfigStore(fileURL: directory.file)
        try await store.save(.default)
        await store.startWatching()
        let stream = store.externalChanges()

        try Data(#"{"grid": {"maxColumns": 7}}"#.utf8).write(to: directory.file, options: .atomic)

        let received = await firstValue(of: stream)
        #expect(received?.grid.maxColumns == 7)
        await store.stop()
    }

    @Test("Ruta's own save does not emit")
    func ownSaveDoesNotEmit() async throws {
        let directory = TempDirectory()
        defer { directory.remove() }
        let store = FileConfigStore(fileURL: directory.file)
        await store.startWatching()
        let stream = store.externalChanges()

        var own = RutaConfig.default
        own.grid.maxColumns = 2
        try await store.save(own)
        // The external edit that follows must be the first thing emitted. If
        // the save had echoed, it would arrive first.
        try Data(#"{"grid": {"maxColumns": 5}}"#.utf8).write(to: directory.file, options: .atomic)

        let received = await firstValue(of: stream)
        #expect(received?.grid.maxColumns == 5)
        await store.stop()
    }

    @Test("A corrupt external edit is skipped and the next good one emits")
    func corruptExternalEditSkipped() async throws {
        let directory = TempDirectory()
        defer { directory.remove() }
        let store = FileConfigStore(fileURL: directory.file)
        try await store.save(.default)
        await store.startWatching()
        let stream = store.externalChanges()

        try Data("{ half an edit".utf8).write(to: directory.file, options: .atomic)
        try Data(#"{"grid": {"maxRows": 5}}"#.utf8).write(to: directory.file, options: .atomic)

        let received = await firstValue(of: stream)
        #expect(received?.grid.maxRows == 5)
        await store.stop()
    }

    @Test("Stopping ends the streams")
    func stopEndsStreams() async throws {
        let directory = TempDirectory()
        defer { directory.remove() }
        let store = FileConfigStore(fileURL: directory.file)
        await store.startWatching()
        let stream = store.externalChanges()
        await store.stop()
        var iterator = stream.makeAsyncIterator()
        #expect(await iterator.next() == nil)
    }

    @Test("The default file URL is per app")
    func defaultURL() {
        let dev = FileConfigStore.defaultFileURL(appName: "Ruta Dev")
        let release = FileConfigStore.defaultFileURL(appName: "Ruta")
        #expect(dev != release)
        #expect(dev.path(percentEncoded: false).hasSuffix("Application Support/Ruta Dev/config.json"))
    }
}
