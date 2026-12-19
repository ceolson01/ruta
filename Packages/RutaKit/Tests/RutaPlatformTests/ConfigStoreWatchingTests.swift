import Foundation
import Testing

@testable import RutaCore
@testable import RutaPlatform

/// `FileConfigStore.externalChanges()`: every way of editing the file is
/// noticed once, and Ruta's own saves never are.
///
/// Each test proves a negative ("nothing else was emitted") with a positive:
/// it makes a second, known change and expects the stream to hold exactly the
/// two. A duplicate or an echo would arrive in between. When the order of two
/// edits matters, a second stream tells the test the first edit has landed
/// before it makes the next, so the store can't read both in one go.
@Suite("FileConfigStore watching")
struct ConfigStoreWatchingTests {
    /// A store that has saved the default config (4 columns) and started
    /// watching. Its watches may not be live yet when this returns; the read
    /// the store makes once they are catches any edit made before then.
    private func watchingStore(for file: TemporaryConfigFile) async throws -> FileConfigStore {
        let store = FileConfigStore(fileURL: file.url)
        try await store.save(.default)
        await store.startWatching()
        return store
    }

    @Test("An atomic external edit is emitted")
    func atomicEdit() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        let store = try await watchingStore(for: file)
        let changes = store.externalChanges()

        try file.replaceAtomically(with: configText(maxColumns: 7))

        #expect(await firstElements(1, of: changes)?.map(\.grid.maxColumns) == [7])
        await store.stop()
    }

    @Test("An in-place edit is emitted exactly once")
    func inPlaceEdit() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        let store = try await watchingStore(for: file)
        let changes = store.externalChanges()
        let firstChange = store.externalChanges()

        // Changes no directory entry, so only the watch on the file sees it.
        try file.overwriteInPlace(with: configText(maxColumns: 6))
        #expect(await firstElements(1, of: firstChange)?.map(\.grid.maxColumns) == [6])
        try file.replaceAtomically(with: configText(maxColumns: 7))

        #expect(await firstElements(2, of: changes)?.map(\.grid.maxColumns) == [6, 7])
        await store.stop()
    }

    @Test("An append is emitted")
    func append() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        // An edit cut short before its closing brace. Loading it fails, but
        // makes it the content the append is compared with.
        try file.overwriteInPlace(with: #"{"grid": {"maxColumns": 6}"#)
        let store = FileConfigStore(fileURL: file.url)
        await #expect(throws: ConfigStoreError.self) { try await store.load() }
        await store.startWatching()
        let changes = store.externalChanges()

        try file.append("}")

        #expect(await firstElements(1, of: changes)?.map(\.grid.maxColumns) == [6])
        await store.stop()
    }

    @Test("A file deleted and created again is still watched")
    func deleteThenRecreate() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        let store = try await watchingStore(for: file)
        let changes = store.externalChanges()
        let recreated = store.externalChanges()

        try file.delete()
        try file.overwriteInPlace(with: configText(maxColumns: 5))
        #expect(await firstElements(1, of: recreated)?.map(\.grid.maxColumns) == [5])
        // Only a watch moved to the new file sees an in-place edit of it.
        try file.overwriteInPlace(with: configText(maxColumns: 6))

        #expect(await firstElements(2, of: changes)?.map(\.grid.maxColumns) == [5, 6])
        await store.stop()
    }

    @Test("Ruta's own save does not emit")
    func ownSaveDoesNotEmit() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        let store = FileConfigStore(fileURL: file.url)
        await store.startWatching()
        let changes = store.externalChanges()

        var own = RutaConfig.default
        own.grid.maxColumns = 2
        try await store.save(own)
        // If the save had echoed, it would arrive before this edit.
        try file.replaceAtomically(with: configText(maxColumns: 5))

        #expect(await firstElements(1, of: changes)?.map(\.grid.maxColumns) == [5])
        await store.stop()
    }

    @Test("An in-place edit after Ruta's own save is emitted, and the save is not")
    func inPlaceEditAfterOwnSave() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        let store = try await watchingStore(for: file)
        let changes = store.externalChanges()

        // The save renames a new file over the watched one, so the file watch
        // has to move to the new file to see the edit that follows.
        var own = RutaConfig.default
        own.grid.maxColumns = 2
        try await store.save(own)
        try file.overwriteInPlace(with: configText(maxColumns: 5))

        #expect(await firstElements(1, of: changes)?.map(\.grid.maxColumns) == [5])
        await store.stop()
    }

    @Test("A corrupt external edit is skipped and the next good one emits")
    func corruptEditSkipped() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        let store = try await watchingStore(for: file)
        let changes = store.externalChanges()

        try file.replaceAtomically(with: "{ half an edit")
        try file.replaceAtomically(with: configText(maxColumns: 5))

        #expect(await firstElements(1, of: changes)?.map(\.grid.maxColumns) == [5])
        await store.stop()
    }

    @Test("An edit made before watching starts is caught up")
    func editBeforeWatching() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        let store = FileConfigStore(fileURL: file.url)
        try await store.save(.default)
        // No watch exists yet, so no event can report this edit. Only the
        // read the store makes once its watches are live can.
        try file.overwriteInPlace(with: configText(maxColumns: 5))

        let changes = store.externalChanges()

        #expect(await firstElements(1, of: changes)?.map(\.grid.maxColumns) == [5])
        await store.stop()
    }

    @Test("Stopping ends the streams")
    func stopEndsStreams() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        let store = FileConfigStore(fileURL: file.url)
        await store.startWatching()
        let changes = store.externalChanges()

        await store.stop()

        #expect(await allElements(of: changes) == [])
    }

    @Test("Releasing a store without stopping it ends its streams")
    func releaseEndsStreams() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        var store: FileConfigStore? = FileConfigStore(fileURL: file.url)
        await store?.startWatching()
        let changes = try #require(store).externalChanges()

        // Its watches hold the store weakly and its streams don't hold it at
        // all, so dropping this reference releases it (once the short task
        // `externalChanges()` started has run).
        store = nil

        #expect(await allElements(of: changes) == [])
    }
}
