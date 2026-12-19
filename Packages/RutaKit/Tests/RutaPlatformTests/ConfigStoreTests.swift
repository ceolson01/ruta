import Foundation
import Testing

@testable import RutaCore
@testable import RutaPlatform

/// Loading and saving. Watching for external edits is in
/// `ConfigStoreWatchingTests`.
@Suite("FileConfigStore")
struct ConfigStoreTests {
    @Test("A missing file loads the default config")
    func missingFile() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        let store = FileConfigStore(fileURL: file.url)
        #expect(try await store.load() == .default)
    }

    @Test("Saving creates the directory and the config loads back")
    func saveThenLoad() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        let store = FileConfigStore(fileURL: file.url)
        var config = RutaConfig.default
        config.grid.maxColumns = 6
        config.groups = [AppGroup(name: "Dev", apps: [AppIdentity(bundleID: "a.b", name: "A")])]
        try await store.save(config)
        #expect(try await store.load() == config)
        #expect(try String(contentsOf: file.url, encoding: .utf8).contains("\n"))
    }

    @Test("A corrupt file throws and does not become the default")
    func corruptFile() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        try file.overwriteInPlace(with: "{ not json")
        let store = FileConfigStore(fileURL: file.url)
        await #expect {
            try await store.load()
        } throws: { error in
            guard case ConfigStoreError.corrupt = error else { return false }
            return true
        }
    }

    @Test("Loading migrates and validates")
    func loadValidates() async throws {
        let file = TemporaryConfigFile()
        defer { file.remove() }
        try file.overwriteInPlace(with: configText(maxColumns: 50))
        let store = FileConfigStore(fileURL: file.url)
        #expect(try await store.load().grid.maxColumns == 8)
    }

    @Test("The default file URL is per app")
    func defaultURL() {
        let dev = FileConfigStore.defaultFileURL(appName: "Ruta Dev")
        let release = FileConfigStore.defaultFileURL(appName: "Ruta")
        #expect(dev != release)
        #expect(dev.path(percentEncoded: false).hasSuffix("Application Support/Ruta Dev/config.json"))
    }
}
