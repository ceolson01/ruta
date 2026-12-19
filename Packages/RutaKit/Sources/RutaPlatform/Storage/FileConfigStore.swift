import CryptoKit
import Foundation
import RutaCore
import os

/// Stores ``RutaConfig`` as JSON on disk and reports edits made from outside.
///
/// ## Lifecycle
/// Create one store per config file. Watching starts lazily, the first time
/// ``externalChanges()`` is called, and holds a file descriptor on the file's
/// directory until ``stop()`` is called. Call ``stop()`` when the app quits or
/// the store is replaced; it cancels the watch, closes the descriptor and ends
/// every change stream. A stopped store still loads and saves but never emits.
///
/// ## Why watch the directory
/// ``save(_:)`` writes atomically (a temporary file renamed over the target),
/// which gives the file a new inode. A watch on the file itself would follow
/// the old, now deleted, inode and go silent after the first save, so we watch
/// the containing directory instead.
///
/// ## Why hashes
/// A directory event doesn't say who wrote. The store remembers a hash of the
/// last content it read or wrote, and emits only when the file's content
/// differs. Ruta's own saves therefore never echo back.
public actor FileConfigStore: ConfigStoring {
    private let fileURL: URL
    private let codec: ConfigCodec
    private let broadcaster = AsyncBroadcaster<RutaConfig>()
    private let logger = Logger.ruta(.config)

    /// Hash of the content most recently read or written by this store.
    private var lastKnownHash: SHA256.Digest?
    private var watcher: (any DispatchSourceFileSystemObject)?
    private var isStopped = false

    /// - Parameters:
    ///   - fileURL: The config file. Its directory is created on first save.
    ///   - codec: Injectable so tests can exercise migrations.
    public init(fileURL: URL, codec: ConfigCodec = ConfigCodec()) {
        self.fileURL = fileURL
        self.codec = codec
    }

    /// `~/Library/Application Support/<appName>/config.json`.
    ///
    /// The app passes its bundle name, so a development build ("Ruta Dev") and
    /// the release build ("Ruta") keep separate files.
    public static func defaultFileURL(appName: String) -> URL {
        let supportDirectory =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support")
        return
            supportDirectory
            .appending(path: appName, directoryHint: .isDirectory)
            .appending(path: "config.json", directoryHint: .notDirectory)
    }

    // MARK: ConfigStoring

    /// Loads, migrates and validates the file. A missing file gives
    /// ``RutaConfig/default``.
    ///
    /// - Throws: ``ConfigStoreError/corrupt(reason:)`` when the file isn't a
    ///   usable config, or the underlying error when it can't be read.
    public func load() async throws -> RutaConfig {
        guard let data = try readFile() else { return .default }
        lastKnownHash = SHA256.hash(data: data)
        return try decode(data)
    }

    /// Writes `config` atomically and remembers its hash so the resulting
    /// directory event isn't reported as an external change.
    public func save(_ config: RutaConfig) async throws {
        let data = try codec.encode(config)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        // No suspension between here and the hash update, so the watcher can't
        // observe the new file before the hash is known.
        try data.write(to: fileURL, options: .atomic)
        lastKnownHash = SHA256.hash(data: data)
    }

    /// A new stream of configs written from outside this store. Starts the
    /// directory watch if it isn't running yet.
    public nonisolated func externalChanges() -> AsyncStream<RutaConfig> {
        // Registering the stream first means no event after this call returns
        // can be missed, even though the watch itself starts a moment later.
        let stream = broadcaster.stream()
        Task { await startWatching() }
        return stream
    }

    /// Stops watching, closes the directory descriptor and ends all streams.
    /// Safe to call more than once.
    public func stop() {
        isStopped = true
        watcher?.cancel()  // The cancel handler closes the descriptor.
        watcher = nil
        broadcaster.finish()
    }

    // MARK: Watching

    /// Starts the directory watch if it isn't running. Idempotent.
    func startWatching() {
        guard watcher == nil, !isStopped else { return }
        let directory = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            logger.error("Cannot create config directory: \(error.localizedDescription, privacy: .public)")
            return
        }
        let descriptor = open(directory.path(percentEncoded: false), O_EVTONLY)
        guard descriptor >= 0 else {
            logger.error("Cannot watch config directory (errno \(errno))")
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: .write, queue: .global(qos: .utility))
        source.setEventHandler { [weak self] in
            guard let self else { return }
            Task { await self.directoryDidChange() }
        }
        source.setCancelHandler { close(descriptor) }
        watcher = source
        source.resume()
    }

    /// Reads the file after a directory event and emits it if its content is
    /// new. Unreadable, deleted or corrupt files are logged and skipped, so a
    /// half-finished hand edit never replaces the running config.
    private func directoryDidChange() {
        guard !isStopped else { return }
        let data: Data
        do {
            guard let contents = try readFile() else { return }
            data = contents
        } catch {
            logger.error("Cannot read changed config: \(error.localizedDescription, privacy: .public)")
            return
        }
        let hash = SHA256.hash(data: data)
        guard hash != lastKnownHash else { return }
        lastKnownHash = hash
        do {
            broadcaster.yield(try decode(data))
        } catch {
            logger.error("Ignoring corrupt external config edit: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: Helpers

    /// The file's contents, or nil when it doesn't exist.
    private func readFile() throws -> Data? {
        do {
            return try Data(contentsOf: fileURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    private func decode(_ data: Data) throws -> RutaConfig {
        do {
            return try codec.decode(data)
        } catch {
            throw ConfigStoreError.corrupt(reason: String(describing: error))
        }
    }
}
